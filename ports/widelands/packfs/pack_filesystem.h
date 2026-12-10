/*
 * A read-only filesystem over Widelands' data packed into a few zip files, for the OSSys port of
 * Widelands (components/ossys-games/ports/widelands: pack.py writes the packs and their index). Added to the
 * Widelands sources by the port's build.sh, and so part of Widelands: GPL-2.0-or-later, as the
 * rest of it.
 *
 * The index (data/.packs/index) names every packed file, where its bytes are in which pack, and
 * how they are stored. It is read when the filesystem is made; a pack is opened the first time a
 * file in it is read, and kept open. Directories are those the index's paths imply.
 */

#ifndef WL_IO_FILESYSTEM_PACK_FILESYSTEM_H
#define WL_IO_FILESYSTEM_PACK_FILESYSTEM_H

#include <memory>
#include <string>

#include "io/filesystem/filesystem.h"

class PackFileSystem : public FileSystem {
public:
	/// The data directory `datadir` holds .packs/index and the packs it names.
	explicit PackFileSystem(const std::string& datadir);
	~PackFileSystem() override = default;

	/// Whether `datadir` has packed data.
	static bool present(const std::string& datadir);

	[[nodiscard]] FilenameSet list_directory(const std::string& path) const override;
	[[nodiscard]] bool is_writable() const override;
	[[nodiscard]] bool file_exists(const std::string& path) const override;
	[[nodiscard]] bool is_directory(const std::string& path) const override;
	void ensure_directory_exists(const std::string& fs_dirname) override;
	void make_directory(const std::string& fs_dirname) override;
	void* load(const std::string& fname, size_t& length) override;
	void write(const std::string& fname, void const* data, size_t length) override;
	StreamRead* open_stream_read(const std::string& fname) override;
	StreamWrite* open_stream_write(const std::string& fname) override;
	FileSystem* make_sub_file_system(const std::string& fs_dirname) override;
	FileSystem* create_sub_file_system(const std::string& fs_dirname, Type) override;
	void fs_unlink(const std::string&) override;
	void fs_rename(const std::string&, const std::string&) override;
	std::string get_basename() override;
	unsigned long long disk_space() override;  // NOLINT

	struct Data;

private:
	PackFileSystem(const std::shared_ptr<Data>& data, const std::string& base);
	/// The path as the index has it ("" the top), or false if it is not under the packed data.
	bool resolve(const std::string& path, std::string& out) const;

	std::shared_ptr<Data> data_;
	/// "" for the data directory itself, else the directory within it that this one shows.
	std::string base_;
};

#endif  // end of include guard: WL_IO_FILESYSTEM_PACK_FILESYSTEM_H
