const std = @import("std");

const server = @import("../server/mod.zig");
const net = std.Io.net;

pub const Error = error{
    HelpRequested,
    MissingValue,
    UnknownArgument,
    FileRequired,
};

/// Returned string fields borrow from `args`; keep that argv storage alive
/// while the server uses the resulting config.
pub fn parse(args: []const []const u8) !server.Config {
    var listen_address = try net.IpAddress.parseLiteral("127.0.0.1:10809");
    var export_name: []const u8 = "";
    var read_only = false;
    var file_path: ?[]const u8 = null;

    var i: usize = 0;
    while (i < args.len) {
        const arg = args[i];
        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            return error.HelpRequested;
        } else if (std.mem.eql(u8, arg, "--listen")) {
            i += 1;
            if (i >= args.len) return error.MissingValue;
            listen_address = try net.IpAddress.parseLiteral(args[i]);
        } else if (std.mem.startsWith(u8, arg, "--listen=")) {
            listen_address = try net.IpAddress.parseLiteral(arg["--listen=".len..]);
        } else if (std.mem.eql(u8, arg, "--export")) {
            i += 1;
            if (i >= args.len) return error.MissingValue;
            export_name = args[i];
        } else if (std.mem.startsWith(u8, arg, "--export=")) {
            export_name = arg["--export=".len..];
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

    const path = file_path orelse return error.FileRequired;

    return .{
        .listen_address = listen_address,
        .export_name = export_name,
        .read_only = read_only,
        .file_path = path,
    };
}

pub fn printUsage() void {
    std.debug.print(
        \\usage: nbd-server --file PATH [--listen IP:PORT] [--export NAME] [--read-only]
        \\
        \\Defaults:
        \\  --listen 127.0.0.1:10809
        \\  --export ""
        \\  writable file export
        \\
        \\PATH must already exist and its current size is exported.
        \\Use --read-only to advertise and enforce a read-only export.
        \\
    , .{});
}

test "parse minimal args" {
    const config = try parse(&.{ "--file", "disk.img", "--listen", "127.0.0.1:18109", "--export", "disk" });

    try std.testing.expectEqualStrings("disk.img", config.file_path);
    try std.testing.expectEqualStrings("disk", config.export_name);
}

test "parse read-only mode" {
    const config = try parse(&.{ "--file", "disk.img", "--read-only" });

    try std.testing.expect(config.read_only);
}

test "parse file storage" {
    const config = try parse(&.{ "--file", "disk.img" });

    try std.testing.expectEqualStrings("disk.img", config.file_path);
}

test "parse requires file storage" {
    try std.testing.expectError(error.FileRequired, parse(&.{}));
}

test "parse rejects removed size option" {
    try std.testing.expectError(error.UnknownArgument, parse(&.{ "--file", "disk.img", "--size", "8M" }));
}

test "parse rejects removed memory alias" {
    try std.testing.expectError(error.UnknownArgument, parse(&.{ "--file", "disk.img", "--memory" }));
}
