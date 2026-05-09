const std = @import("std");

const server = @import("../server/mod.zig");

pub const Error = error{
    HelpRequested,
    MissingValue,
    UnknownArgument,
    InvalidSize,
    SizeOverflow,
    SizeNotAllowedWithFile,
};

/// Returned string fields borrow from `args`; keep that argv storage alive
/// while the server uses the resulting config.
pub fn parse(args: []const []const u8) !server.Config {
    var listen_address = try std.net.Address.parseIpAndPort("127.0.0.1:10809");
    var export_info = server.Export{
        .size = 64 * 1024 * 1024,
    };
    var read_only = false;
    var size_was_set = false;
    var file_path: ?[]const u8 = null;

    var i: usize = 0;
    while (i < args.len) {
        const arg = args[i];
        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            return error.HelpRequested;
        } else if (std.mem.eql(u8, arg, "--listen")) {
            i += 1;
            if (i >= args.len) return error.MissingValue;
            listen_address = try std.net.Address.parseIpAndPort(args[i]);
        } else if (std.mem.startsWith(u8, arg, "--listen=")) {
            listen_address = try std.net.Address.parseIpAndPort(arg["--listen=".len..]);
        } else if (std.mem.eql(u8, arg, "--size")) {
            i += 1;
            if (i >= args.len) return error.MissingValue;
            export_info.size = try parseSize(args[i]);
            size_was_set = true;
        } else if (std.mem.startsWith(u8, arg, "--size=")) {
            export_info.size = try parseSize(arg["--size=".len..]);
            size_was_set = true;
        } else if (std.mem.eql(u8, arg, "--export")) {
            i += 1;
            if (i >= args.len) return error.MissingValue;
            export_info.name = args[i];
        } else if (std.mem.startsWith(u8, arg, "--export=")) {
            export_info.name = arg["--export=".len..];
        } else if (std.mem.eql(u8, arg, "--file")) {
            i += 1;
            if (i >= args.len) return error.MissingValue;
            file_path = args[i];
        } else if (std.mem.startsWith(u8, arg, "--file=")) {
            file_path = arg["--file=".len..];
        } else if (std.mem.eql(u8, arg, "--writable")) {
            read_only = false;
        } else if (std.mem.eql(u8, arg, "--read-only")) {
            read_only = true;
        } else {
            return error.UnknownArgument;
        }
        i += 1;
    }

    if (file_path != null and size_was_set) return error.SizeNotAllowedWithFile;

    return .{
        .listen_address = listen_address,
        .export_info = export_info,
        .read_only = read_only,
        .file_path = file_path,
    };
}

pub fn printUsage() void {
    std.debug.print(
        \\usage: nbd-server [--listen IP:PORT] [--size SIZE] [--export NAME] [--file PATH] [--read-only]
        \\
        \\Defaults:
        \\  --listen 127.0.0.1:10809
        \\  --size 64M
        \\  --export ""
        \\  writable in-memory export
        \\
        \\SIZE accepts optional K, M, or G suffixes using powers of 1024.
        \\With --file, PATH must already exist and its current size is exported.
        \\--size cannot be combined with --file.
        \\Use --read-only to advertise and enforce a read-only export.
        \\
    , .{});
}

pub fn parseSize(raw: []const u8) Error!u64 {
    if (raw.len == 0) return error.InvalidSize;

    var number = raw;
    var multiplier: u64 = 1;
    switch (std.ascii.toLower(raw[raw.len - 1])) {
        'k' => {
            number = raw[0 .. raw.len - 1];
            multiplier = 1024;
        },
        'm' => {
            number = raw[0 .. raw.len - 1];
            multiplier = 1024 * 1024;
        },
        'g' => {
            number = raw[0 .. raw.len - 1];
            multiplier = 1024 * 1024 * 1024;
        },
        else => {},
    }

    if (number.len == 0) return error.InvalidSize;
    const value = std.fmt.parseUnsigned(u64, number, 10) catch return error.InvalidSize;
    return std.math.mul(u64, value, multiplier) catch error.SizeOverflow;
}

test "parse sizes" {
    try std.testing.expectEqual(@as(u64, 1), try parseSize("1"));
    try std.testing.expectEqual(@as(u64, 1024), try parseSize("1K"));
    try std.testing.expectEqual(@as(u64, 2 * 1024 * 1024), try parseSize("2m"));
    try std.testing.expectEqual(@as(u64, 3 * 1024 * 1024 * 1024), try parseSize("3G"));

    try std.testing.expectError(error.InvalidSize, parseSize(""));
    try std.testing.expectError(error.InvalidSize, parseSize("M"));
    try std.testing.expectError(error.InvalidSize, parseSize("12x"));
}

test "parse minimal args" {
    const config = try parse(&.{ "--listen", "127.0.0.1:18109", "--size", "8M", "--export", "disk" });

    try std.testing.expectEqual(@as(u64, 8 * 1024 * 1024), config.export_info.size);
    try std.testing.expectEqualStrings("disk", config.export_info.name);
}

test "parse read-only mode" {
    const config = try parse(&.{"--read-only"});

    try std.testing.expect(config.read_only);
}

test "parse file storage" {
    const config = try parse(&.{ "--file", "disk.img" });

    try std.testing.expectEqualStrings("disk.img", config.file_path.?);
}

test "parse rejects size with file storage" {
    try std.testing.expectError(error.SizeNotAllowedWithFile, parse(&.{ "--file", "disk.img", "--size", "8M" }));
}

test "parse rejects removed memory alias" {
    try std.testing.expectError(error.UnknownArgument, parse(&.{"--memory"}));
}
