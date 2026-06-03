const std = @import("std");
const storage = @import("storage.zig");

pub const InitError = std.Io.File.OpenError || std.Io.File.LengthError;

pub const Device = struct {
    io: std.Io,
    file: std.Io.File,
    size_bytes: u64,
    read_only: bool,

    pub fn init(io: std.Io, path: []const u8, read_only: bool) InitError!Device {
        const mode: std.Io.Dir.OpenFileOptions.Mode = if (read_only) .read_only else .read_write;
        const options: std.Io.Dir.OpenFileOptions = .{ .mode = mode };
        const file = try std.Io.Dir.cwd().openFile(io, path, options);
        errdefer file.close(io);
        return .{
            .io = io,
            .file = file,
            .size_bytes = try file.length(io),
            .read_only = read_only,
        };
    }

    pub fn deinit(self: *Device) void {
        self.file.close(self.io);
        self.* = undefined;
    }

    pub fn size(self: *Device) u64 {
        return self.size_bytes;
    }

    pub fn read(self: *Device, offset: u64, out: []u8) storage.Error!void {
        if (!storage.containsRange(self.size_bytes, offset, out.len)) return error.OutOfRange;
        const read_len = self.file.readPositionalAll(self.io, out, offset) catch return error.InputOutput;
        if (read_len != out.len) return error.InputOutput;
    }

    pub fn write(self: *Device, offset: u64, data: []const u8) storage.Error!void {
        if (self.read_only) return error.ReadOnly;
        if (!storage.containsRange(self.size_bytes, offset, data.len)) return error.OutOfRange;
        self.file.writePositionalAll(self.io, data, offset) catch return error.InputOutput;
    }

    pub fn flush(self: *Device) storage.Error!void {
        self.file.sync(self.io) catch return error.InputOutput;
    }

    pub fn storageDevice(self: *Device) storage.Device {
        return .{
            .ptr = self,
            .vtable = &vtable,
        };
    }
};

const vtable = storage.VTable{
    .size = size,
    .is_read_only = isReadOnly,
    .read = read,
    .write = write,
    .flush = flush,
};

fn cast(ptr: *anyopaque) *Device {
    return @ptrCast(@alignCast(ptr));
}

fn size(ptr: *anyopaque) u64 {
    return cast(ptr).size();
}

fn isReadOnly(ptr: *anyopaque) bool {
    return cast(ptr).read_only;
}

fn read(ptr: *anyopaque, offset: u64, out: []u8) storage.Error!void {
    return cast(ptr).read(offset, out);
}

fn write(ptr: *anyopaque, offset: u64, data: []const u8) storage.Error!void {
    return cast(ptr).write(offset, data);
}

fn flush(ptr: *anyopaque) storage.Error!void {
    return cast(ptr).flush();
}

test "file storage opens existing writable file" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile(std.testing.io, "disk.img", .{ .read = true });
    defer file.close(std.testing.io);
    try file.writeStreamingAll(std.testing.io, "existing");

    var path_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    var device = try Device.init(std.testing.io, path, false);
    defer device.deinit();

    try std.testing.expectEqual(@as(u64, 8), device.size());
    try device.write(0, "changed!");

    var buf: [8]u8 = undefined;
    try device.read(0, &buf);
    try std.testing.expectEqualSlices(u8, "changed!", &buf);
}

test "file storage requires an existing file" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    try std.testing.expectError(error.FileNotFound, Device.init(std.testing.io, path, false));
}

test "file storage supports read-only mode" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile(std.testing.io, "disk.img", .{ .read = true });
    defer file.close(std.testing.io);
    try file.writeStreamingAll(std.testing.io, "existing");

    var path_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    var device = try Device.init(std.testing.io, path, true);
    defer device.deinit();

    try std.testing.expect(device.storageDevice().isReadOnly());
    try std.testing.expectEqual(@as(u64, 8), device.size());
    try std.testing.expectError(error.ReadOnly, device.write(0, "x"));
    try device.storageDevice().flush();
}

test "file storage rejects out-of-range access" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile(std.testing.io, "disk.img", .{ .read = true });
    defer file.close(std.testing.io);
    try file.writeStreamingAll(std.testing.io, "readonly");

    var path_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    var device = try Device.init(std.testing.io, path, false);
    defer device.deinit();

    try std.testing.expectEqual(@as(u64, 8), device.size());
    var buf: [4]u8 = undefined;
    try device.read(4, &buf);
    try std.testing.expectError(error.OutOfRange, device.read(5, &buf));
    try std.testing.expectError(error.OutOfRange, device.write(5, "abcd"));
}

test "file storage flushes through storage interface" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile(std.testing.io, "disk.img", .{ .read = true });
    defer file.close(std.testing.io);
    try file.writeStreamingAll(std.testing.io, "existing");

    var path_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    var file_device = try Device.init(std.testing.io, path, false);
    defer file_device.deinit();

    const device = file_device.storageDevice();
    try device.write(0, "changed!");
    try device.flush();
}

fn tmpDiskPath(tmp: *std.testing.TmpDir, out: []u8) ![]const u8 {
    var dir_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const dir_path_len = try tmp.dir.realPath(std.testing.io, &dir_buf);
    const dir_path = dir_buf[0..dir_path_len];
    return std.fmt.bufPrint(out, "{s}{c}disk.img", .{ dir_path, std.Io.Dir.path.sep });
}
