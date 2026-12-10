/*
 * A read-only filesystem over Widelands' data packed into a few zip files, for the OSSys port of
 * Widelands: see pack_filesystem.h. GPL-2.0-or-later, as the rest of Widelands.
 */

#include "io/filesystem/pack_filesystem.h"

#include <fcntl.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <mutex>
#include <set>
#include <unordered_map>
#include <vector>

#include <zlib.h>

#include "base/log.h"
#include "base/wexception.h"
#include "io/filesystem/filesystem_exceptions.h"
#include "io/streamread.h"

namespace {

struct Entry {
	uint32_t pack;
	uint64_t offset;
	uint32_t stored;
	uint32_t size;
	uint32_t method;
};

/// A packed file's bytes, read whole, as a stream.
class PackStreamRead : public StreamRead {
public:
	PackStreamRead(void* bytes, size_t length) : bytes_(static_cast<char*>(bytes)), length_(length) {
	}
	~PackStreamRead() override {
		free(bytes_);
	}
	size_t data(void* read_data, size_t bufsize) override {
		const size_t n = std::min(bufsize, length_ - at_);
		memcpy(read_data, bytes_ + at_, n);
		at_ += n;
		return n;
	}
	[[nodiscard]] bool end_of_file() const override {
		return at_ >= length_;
	}

private:
	char* bytes_;
	size_t length_;
	size_t at_{0};
};

[[noreturn]] void read_only(const char* what, const std::string& name) {
	throw wexception("PackFileSystem::%s: %s: the packed data cannot be changed", what, name.c_str());
}

}  // namespace

struct PackFileSystem::Data {
	/// How many packs are kept open at once. (On OSSys an open file of the image holds all its
	/// bytes in memory, so the packs read longest ago are closed: what is held stays below
	/// kKeepOpen packs, and reading in the order the data was packed seldom opens one again.)
	static constexpr size_t kKeepOpen = 4;

	std::string root;   // the data directory, canonical
	std::string packs;  // its .packs directory, with a slash
	std::vector<std::string> names;
	std::vector<int> fds;
	std::vector<uint64_t> used;  // when each open pack was last read (a count of reads)
	uint64_t reads{0};
	size_t open_count{0};
	std::mutex reading;
	std::unordered_map<std::string, Entry> files;
	std::unordered_map<std::string, std::set<std::string>> dirs;  // each directory's children, as whole paths

	/// Reads `length` bytes at `offset` of pack `pack` (one read at a time: a pack may be closed).
	void read(uint32_t pack, uint64_t offset, char* into, size_t length, const std::string& fname) {
		std::lock_guard<std::mutex> hold(reading);
		if (fds[pack] < 0) {
			if (open_count >= kKeepOpen) {
				size_t oldest = fds.size();
				for (size_t i = 0; i < fds.size(); ++i) {
					if (fds[i] >= 0 && (oldest == fds.size() || used[i] < used[oldest])) {
						oldest = i;
					}
				}
				close(fds[oldest]);
				fds[oldest] = -1;
				--open_count;
			}
			const std::string path = packs + names[pack];
			fds[pack] = open(path.c_str(), O_RDONLY | O_CLOEXEC);
			if (fds[pack] < 0) {
				throw FileError("PackFileSystem", path, strerror(errno));
			}
			++open_count;
			verb_log_info("PackFileSystem: opened %s\n", names[pack].c_str());
		}
		used[pack] = ++reads;
		for (size_t got = 0; got < length;) {
			const ssize_t n = pread(fds[pack], into + got, length - got, offset + got);
			if (n <= 0) {
				throw FileError("PackFileSystem::load", fname, n < 0 ? strerror(errno) : "the pack is short");
			}
			got += n;
		}
	}
};

bool PackFileSystem::present(const std::string& datadir) {
	return access((datadir + "/.packs/index").c_str(), R_OK) == 0;
}

PackFileSystem::PackFileSystem(const std::string& datadir) : data_(std::make_shared<Data>()) {
	root_ = canonicalize_name(datadir);
	data_->root = root_;
	data_->packs = root_ + "/.packs/";
	const std::string index = data_->packs + "index";
	FILE* f = fopen(index.c_str(), "rb");
	if (f == nullptr) {
		throw FileNotFoundError("PackFileSystem", index);
	}
	std::string text;
	char buffer[65536];
	for (size_t n; (n = fread(buffer, 1, sizeof(buffer), f)) > 0;) {
		text.append(buffer, n);
	}
	fclose(f);
	if (text.rfind("widelands-packs 1\n", 0) != 0) {
		throw FileTypeError("PackFileSystem", index, "not an index of packs");
	}
	data_->dirs[""];
	size_t at = text.find('\n') + 1;
	while (at < text.size()) {
		size_t end = text.find('\n', at);
		if (end == std::string::npos) {
			end = text.size();
		}
		const std::string line = text.substr(at, end - at);
		at = end + 1;
		if (line.rfind("P\t", 0) == 0) {
			data_->names.push_back(line.substr(2));
			data_->fds.push_back(-1);
			data_->used.push_back(0);
			continue;
		}
		if (line.rfind("F\t", 0) != 0) {
			continue;
		}
		const size_t tab = line.find('\t', 2);
		if (tab == std::string::npos) {
			throw FileTypeError("PackFileSystem", index, "a line without its fields");
		}
		const std::string path = line.substr(2, tab - 2);
		Entry e{};
		unsigned long long offset = 0;
		if (sscanf(line.c_str() + tab + 1, "%u\t%llu\t%u\t%u\t%u", &e.pack, &offset, &e.stored, &e.size,
		           &e.method) != 5 ||
		    e.pack >= data_->names.size() || (e.method != 0 && e.method != 8)) {
			throw FileTypeError("PackFileSystem", index, "a line that cannot be read: " + path);
		}
		e.offset = offset;
		data_->files.emplace(path, e);
		// Every directory above the file, each in its parent's list.
		std::string child = path;
		for (size_t slash; (slash = child.rfind('/')) != std::string::npos;) {
			const std::string parent = child.substr(0, slash);
			auto [it, fresh] = data_->dirs.try_emplace(parent);
			it->second.insert(child);
			if (!fresh) {
				break;
			}
			child = parent;
		}
		data_->dirs[""].insert(child.substr(0, child.find('/')));
	}
}

PackFileSystem::PackFileSystem(const std::shared_ptr<Data>& data, const std::string& base)
   : data_(data), base_(base) {
	root_ = base.empty() ? data->root : data->root + "/" + base;
}

bool PackFileSystem::resolve(const std::string& path, std::string& out) const {
	const std::string full = canonicalize_name(path);
	const std::string& top = data_->root;
	if (full == top) {
		out.clear();
		return true;
	}
	if (full.size() > top.size() && full.compare(0, top.size(), top) == 0 && full[top.size()] == '/') {
		out = full.substr(top.size() + 1);
		return true;
	}
	return false;
}

FilenameSet PackFileSystem::list_directory(const std::string& path) const {
	FilenameSet results;
	std::string at;
	if (!resolve(path, at)) {
		return results;
	}
	const auto it = data_->dirs.find(at);
	if (it == data_->dirs.end()) {
		return results;
	}
	// (Paths as RealFSImpl gives them: from this filesystem's own top.)
	const size_t cut = base_.empty() ? 0 : base_.size() + 1;
	for (const std::string& child : it->second) {
		if (child.size() > cut && (cut == 0 || child.compare(0, cut - 1, base_) == 0)) {
			results.insert(child.substr(cut));
		}
	}
	return results;
}

bool PackFileSystem::is_writable() const {
	return false;
}

bool PackFileSystem::file_exists(const std::string& path) const {
	std::string at;
	return resolve(path, at) && (data_->files.count(at) != 0 || data_->dirs.count(at) != 0);
}

bool PackFileSystem::is_directory(const std::string& path) const {
	std::string at;
	return resolve(path, at) && data_->dirs.count(at) != 0;
}

void PackFileSystem::ensure_directory_exists(const std::string& fs_dirname) {
	if (!is_directory(fs_dirname)) {
		read_only("ensure_directory_exists", fs_dirname);
	}
}

void PackFileSystem::make_directory(const std::string& fs_dirname) {
	read_only("make_directory", fs_dirname);
}

void* PackFileSystem::load(const std::string& fname, size_t& length) {
	std::string at;
	const auto it = resolve(fname, at) ? data_->files.find(at) : data_->files.end();
	if (it == data_->files.end()) {
		// (FileError, as RealFSImpl::load throws for a file not there, not FileNotFoundError: Profile::read takes
		// the second as an empty profile, while the map packets expect the first. A scenario's map without a
		// version file, campaigns/bar01.wmf among them, then stopped on "section [global] not found".)
		throw FileError("PackFileSystem::load", fname, "could not open file for reading");
	}
	const Entry& e = it->second;
	char* stored = static_cast<char*>(malloc(e.stored + 1));
	if (stored == nullptr) {
		throw std::bad_alloc();
	}
	try {
		data_->read(e.pack, e.offset, stored, e.stored, fname);
	} catch (...) {
		free(stored);
		throw;
	}
	if (e.method == 0) {
		stored[e.size] = 0;
		length = e.size;
		return stored;
	}
	char* bytes = static_cast<char*>(malloc(e.size + 1));
	if (bytes == nullptr) {
		free(stored);
		throw std::bad_alloc();
	}
	z_stream z{};
	int r = inflateInit2(&z, -MAX_WBITS);
	if (r == Z_OK) {
		z.next_in = reinterpret_cast<Bytef*>(stored);
		z.avail_in = e.stored;
		z.next_out = reinterpret_cast<Bytef*>(bytes);
		z.avail_out = e.size;
		r = inflate(&z, Z_FINISH);
		inflateEnd(&z);
	}
	free(stored);
	if (r != Z_STREAM_END || z.total_out != e.size) {
		free(bytes);
		throw FileError("PackFileSystem::load", fname, "its packed bytes cannot be unpacked");
	}
	bytes[e.size] = 0;
	length = e.size;
	return bytes;
}

void PackFileSystem::write(const std::string& fname, void const* /* data */, size_t /* length */) {
	read_only("write", fname);
}

StreamRead* PackFileSystem::open_stream_read(const std::string& fname) {
	size_t length = 0;
	void* bytes = load(fname, length);
	return new PackStreamRead(bytes, length);
}

StreamWrite* PackFileSystem::open_stream_write(const std::string& fname) {
	read_only("open_stream_write", fname);
}

FileSystem* PackFileSystem::make_sub_file_system(const std::string& fs_dirname) {
	std::string at;
	if (!resolve(fs_dirname, at) || data_->dirs.count(at) == 0) {
		throw FileNotFoundError("PackFileSystem::make_sub_file_system", fs_dirname);
	}
	return new PackFileSystem(data_, at);
}

FileSystem* PackFileSystem::create_sub_file_system(const std::string& fs_dirname, Type /* type */) {
	read_only("create_sub_file_system", fs_dirname);
}

void PackFileSystem::fs_unlink(const std::string& name) {
	read_only("fs_unlink", name);
}

void PackFileSystem::fs_rename(const std::string& old_name, const std::string& /* new_name */) {
	read_only("fs_rename", old_name);
}

std::string PackFileSystem::get_basename() {
	return root_;
}

unsigned long long PackFileSystem::disk_space() {  // NOLINT
	return 0;
}
