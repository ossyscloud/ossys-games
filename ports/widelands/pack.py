# Packs Widelands' data for the OSSys image (run by build.sh on the build machine):
#
#   python3 -I pack.py <source data directory> <staged data directory> <directory>...
#
# The image's manifest has an entry for every file, and every boot reads the manifest: the data's
# 22,000 files tripled it. So the named directories of the source's data are packed into a few zip
# files, data/.packs/NN.zip, with one index, data/.packs/index, which the program reads at start
# (pack_filesystem.cc, added to Widelands by build.sh): every path with its pack, the offset of its
# bytes in the pack, their size there and unpacked, and how they are stored (0 stored, 8 deflated).
# A pack is opened only when a file in it is read; listing a directory or asking whether a file is
# there needs the index alone.
#
# What goes together: the files that are read together. Text (Lua, configuration, ...) is packed
# apart from pictures and sound, so that loading a game, which reads every tribe's and the world's
# scripts, opens the few text packs and not the pictures of every tribe; translations go by
# language, not by text domain. Media are in path order (one tribe's workers together). A pack is
# cut at PACK_LIMIT bytes (as stored) or where the kind changes. A file of more than LOOSE_OVER
# bytes, and the music, are left as files (a pack holds whatever it has while it is open).
#
# A member is deflated when that saves a tenth, else stored (pictures and sound are compressed
# already). Times are fixed, so the packs are the same for the same input.
import os
import sys
import zipfile
import zlib

PACK_LIMIT = 8 << 20
LOOSE_OVER = 4 << 20
LOOSE_DIRS = ("music/",)
MEDIA = {".png", ".jpg", ".jpeg", ".ogg", ".wav", ".ttf", ".otf"}


def kind(path):
    parts = path.split("/")
    if len(parts) == 4 and parts[:2] == ["i18n", "translations"] and parts[3].endswith(".po"):
        return ("2-translations", parts[3][:-3])  # the language
    if os.path.splitext(path)[1].lower() in MEDIA:
        return ("1-media", "")
    return ("0-text", "")


def main():
    source, stage, dirs = sys.argv[1], sys.argv[2], sys.argv[3:]
    files = []
    for d in dirs:
        for root, subdirs, names in os.walk(os.path.join(source, d)):
            subdirs.sort()
            for name in names:
                full = os.path.join(root, name)
                if os.path.isfile(full) and not os.path.islink(full):
                    files.append(os.path.relpath(full, source).replace(os.sep, "/"))
    loose, packed = [], []
    for path in files:
        size = os.path.getsize(os.path.join(source, path))
        (loose if size > LOOSE_OVER or path.startswith(LOOSE_DIRS) else packed).append(path)
    packed.sort(key=lambda p: (kind(p), p.split("/")[3] if kind(p)[0] == "2-translations" else "", p))

    out = os.path.join(stage, ".packs")
    os.makedirs(out, exist_ok=True)
    index = []  # (path, pack, offset, stored size, size, method)
    pack_names = []
    zf = None
    used = 0
    last = None
    members = []

    def close():
        nonlocal zf
        if zf is None:
            return
        zf.close()
        # (The bytes of a member start after its local header, whose name and extra fields have
        # lengths of their own: read back from the pack, as written.)
        with open(os.path.join(out, pack_names[-1]), "rb") as f:
            for info, path in members:
                f.seek(info.header_offset)
                header = f.read(30)
                assert header[:4] == b"PK\x03\x04", path
                n = int.from_bytes(header[26:28], "little")
                e = int.from_bytes(header[28:30], "little")
                index.append((path, len(pack_names) - 1, info.header_offset + 30 + n + e, info.compress_size, info.file_size, info.compress_type))
        zf = None
        members.clear()

    for path in packed:
        with open(os.path.join(source, path), "rb") as f:
            data = f.read()
        deflated = zlib.compressobj(9, zlib.DEFLATED, -15)
        small = deflated.compress(data) + deflated.flush()
        method = zipfile.ZIP_DEFLATED if len(small) < len(data) * 0.9 else zipfile.ZIP_STORED
        stored = len(small) if method == zipfile.ZIP_DEFLATED else len(data)
        k = kind(path)
        if zf is not None and (used + stored > PACK_LIMIT or k[0] != last):
            close()
        if zf is None:
            pack_names.append("%02d.zip" % len(pack_names))
            zf = zipfile.ZipFile(os.path.join(out, pack_names[-1]), "w")
            used = 0
            last = k[0]
        info = zipfile.ZipInfo(path, date_time=(1980, 1, 1, 0, 0, 0))
        info.compress_type = method
        info.external_attr = 0o644 << 16
        zf.writestr(info, data, compress_type=method, compresslevel=9)
        members.append((info, path))
        used += stored
    close()

    with open(os.path.join(out, "index"), "w", encoding="utf-8", newline="\n") as f:
        f.write("widelands-packs 1\n")
        for name in pack_names:
            f.write("P\t%s\n" % name)
        for row in index:
            assert "\t" not in row[0] and "\n" not in row[0], row[0]
            f.write("F\t%s\t%d\t%d\t%d\t%d\t%d\n" % row)

    for path in loose:
        target = os.path.join(stage, path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        try:
            os.link(os.path.join(source, path), target)
        except OSError:
            with open(os.path.join(source, path), "rb") as a, open(target, "wb") as b:
                b.write(a.read())

    size = sum(os.path.getsize(os.path.join(out, n)) for n in pack_names)
    print("packed %d files into %d packs (%d KiB), %d left as files" % (len(packed), len(pack_names), size // 1024, len(loose)))


main()
