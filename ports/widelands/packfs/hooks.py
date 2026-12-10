# Adds pack_filesystem.{h,cc} to Widelands' sources and the few lines that use it (run by build.sh
# on the unpacked sources: python3 -I hooks.py <source directory>). Each change checks that the
# text it changes is there, so a new release that moved it stops the build here.
#
#   - src/io/filesystem/CMakeLists.txt: the two files are in the io_filesystem library.
#   - wlapplication.cc: the packed data is a layer of g_fs over the data directory, when there.
#   - layered_filesystem.cc: a sub filesystem (a map's .wmf directory) may come from a layer that
#     cannot be written (the packs); before, only from one that could, or the real directory.
#   - base/i18n.cc: tinygettext reads the translations through g_fs, not from the disk.
#   - ui_fsmenu/options.cc: the list of languages is read through g_fs likewise.
import os
import shutil
import sys

src = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))


def change(path, old, new, count=1):
    full = os.path.join(src, path)
    with open(full, encoding="utf-8") as f:
        text = f.read()
    if text.count(old) != count:
        sys.exit("port: widelands: %s has changed (%r)" % (path, old[:60]))
    with open(full, "w", encoding="utf-8") as f:
        f.write(text.replace(old, new))


for name in ("pack_filesystem.h", "pack_filesystem.cc"):
    shutil.copyfile(os.path.join(here, name), os.path.join(src, "src/io/filesystem", name))

change("src/io/filesystem/CMakeLists.txt", "    layered_filesystem.h\n",
       "    layered_filesystem.h\n    pack_filesystem.cc\n    pack_filesystem.h\n")

change("src/wlapplication.cc", '#include "io/filesystem/layered_filesystem.h"\n',
       '#include "io/filesystem/layered_filesystem.h"\n#include "io/filesystem/pack_filesystem.h"\n')
change("src/wlapplication.cc", "\tg_fs->add_file_system(&FileSystem::create(datadir_));\n",
       "\tg_fs->add_file_system(&FileSystem::create(datadir_));\n"
       "\tif (PackFileSystem::present(datadir_)) {\n"
       "\t\tlog_info(\"Adding the packed data in: %s/.packs\\n\", datadir_.c_str());\n"
       "\t\tg_fs->add_file_system(new PackFileSystem(datadir_));\n"
       "\t}\n")

change("src/io/filesystem/layered_filesystem.cc",
       "\ttry {\n\t\treturn &FileSystem::create(canonicalize_name(dirname));\n",
       "\tfor (auto it = filesystems_.rbegin(); it != filesystems_.rend(); ++it) {\n"
       "\t\tif (!(*it)->is_writable() && (*it)->is_directory(dirname)) {\n"
       "\t\t\treturn (*it)->make_sub_file_system(dirname);\n"
       "\t\t}\n"
       "\t}\n\n"
       "\ttry {\n\t\treturn &FileSystem::create(canonicalize_name(dirname));\n")

change("src/base/i18n.cc", '#include "third_party/tinygettext/include/tinygettext/log.hpp"\n',
       '#include "third_party/tinygettext/include/tinygettext/file_system.hpp"\n'
       '#include "third_party/tinygettext/include/tinygettext/log.hpp"\n')
change("src/base/i18n.cc", "struct DictionaryCache {\n\ttinygettext::DictionaryManager manager;\n",
       "// tinygettext's files, read through g_fs (the translations may be packed).\n"
       "class GlobalFsForTinygettext : public tinygettext::FileSystem {\n"
       "public:\n"
       "\tstd::vector<std::string> open_directory(const std::string& pathname) override {\n"
       "\t\tstd::vector<std::string> names;\n"
       "\t\tfor (const std::string& f : g_fs->list_directory(pathname)) {\n"
       "\t\t\tnames.emplace_back(::FileSystem::fs_filename(f.c_str()));\n"
       "\t\t}\n"
       "\t\treturn names;\n"
       "\t}\n"
       "\tstd::unique_ptr<std::istream> open_file(const std::string& filename) override {\n"
       "\t\ttry {\n"
       "\t\t\tsize_t length = 0;\n"
       "\t\t\tvoid* bytes = g_fs->load(filename, length);\n"
       "\t\t\tstd::string text(static_cast<char*>(bytes), length);\n"
       "\t\t\tfree(bytes);\n"
       "\t\t\treturn std::make_unique<std::istringstream>(text);\n"
       "\t\t} catch (const std::exception&) {\n"
       "\t\t\treturn nullptr;\n"
       "\t\t}\n"
       "\t}\n"
       "};\n\n"
       "struct DictionaryCache {\n"
       "\ttinygettext::DictionaryManager manager{std::unique_ptr<tinygettext::FileSystem>(new GlobalFsForTinygettext())};\n")
change("src/base/i18n.cc", "#include <memory>\n", "#include <memory>\n#include <sstream>\n#include <vector>\n")

change("src/ui_fsmenu/options.cc",
       '\t\tstd::unique_ptr<FileSystem> fs(&FileSystem::create(i18n::get_localedir() + "/widelands"));\n',
       '\t\tstd::unique_ptr<FileSystem> fs(g_fs->make_sub_file_system(i18n::get_localedir() + "/widelands"));\n')
