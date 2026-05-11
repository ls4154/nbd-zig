const std = @import("std");
const storage = @import("storage.zig");

pub const InitError = std.fs.File.OpenError || std.fs.File.GetEndPosError;

pub const Device = struct {
    file: std.fs.File,
    size_bytes: u64,
    read_only: bool,

    pub fn init(path: []const u8, read_only: bool) InitError!Device {
        const mode: std.fs.File.OpenMode = if (read_only) .read_only else .read_write;
        const file = try std.fs.cwd().openFile(path, .{ .mode = mode });
        errdefer file.close();
        return .{
            .file = file,
            .size_bytes = try file.getEndPos(),
            .read_only = read_only,
        };
    }

    pub fn deinit(self: *Device) void {
        self.file.close();
        self.* = undefined;
    }

    pub fn size(self: *Device) u64 {
        return self.size_bytes;
    }

    pub fn read(self: *Device, offset: u64, out: []u8) storage.Error!void {
        if (!storage.containsRange(self.size_bytes, offset, out.len)) return error.OutOfRange;
        const read_len = self.file.preadAll(out, offset) catch return error.InputOutput;
        if (read_len != out.len) return error.InputOutput;
    }

    pub fn write(self: *Device, offset: u64, data: []const u8) storage.Error!void {
        if (self.read_only) return error.ReadOnly;
        if (!storage.containsRange(self.size_bytes, offset, data.len)) return error.OutOfRange;
        self.file.pwriteAll(data, offset) catch return error.InputOutput;
    }

    pub fn flush(self: *Device) storage.Error!void {
        self.file.sync() catch return error.InputOutput;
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

    const file = try tmp.dir.createFile("disk.img", .{ .read = true });
    defer file.close();
    try file.writeAll("existing");

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    var device = try Device.init(path, false);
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

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    try std.testing.expectError(error.FileNotFound, Device.init(path, false));
}

test "file storage supports read-only mode" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile("disk.img", .{ .read = true });
    defer file.close();
    try file.writeAll("existing");

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    var device = try Device.init(path, true);
    defer device.deinit();

    try std.testing.expect(device.storageDevice().isReadOnly());
    try std.testing.expectEqual(@as(u64, 8), device.size());
    try std.testing.expectError(error.ReadOnly, device.write(0, "x"));
    try device.storageDevice().flush();
}

test "file storage rejects out-of-range access" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const file = try tmp.dir.createFile("disk.img", .{ .read = true });
    defer file.close();
    try file.writeAll("readonly");

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    var device = try Device.init(path, false);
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

    const file = try tmp.dir.createFile("disk.img", .{ .read = true });
    defer file.close();
    try file.writeAll("existing");

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const path = try tmpDiskPath(&tmp, &path_buf);

    var file_device = try Device.init(path, false);
    defer file_device.deinit();

    const device = file_device.storageDevice();
    try device.write(0, "changed!");
    try device.flush();
}

fn tmpDiskPath(tmp: *std.testing.TmpDir, out: []u8) ![]const u8 {
    var dir_buf: [std.fs.max_path_bytes]u8 = undefined;
    const dir_path = try tmp.dir.realpath(".", &dir_buf);
    return std.fmt.bufPrint(out, "{s}{c}disk.img", .{ dir_path, std.fs.path.sep });
}
