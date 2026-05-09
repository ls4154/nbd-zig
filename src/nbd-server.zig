const std = @import("std");
const nbd = @import("nbd");

pub fn main() !u8 {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();

    const allocator = gpa.allocator();
    const argv = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, argv);

    const config = nbd.cli.parse(argv[1..]) catch |err| switch (err) {
        error.HelpRequested => {
            nbd.cli.printUsage();
            return 0;
        },
        else => {
            printParseError(err);
            return 1;
        },
    };

    nbd.server.run(config, allocator) catch |err| {
        std.debug.print("nbd server failed: {s}\n", .{@errorName(err)});
        return 1;
    };
    return 0;
}

fn printParseError(err: anyerror) void {
    switch (err) {
        error.MissingValue => std.debug.print("invalid arguments: missing value\n", .{}),
        error.UnknownArgument => std.debug.print("invalid arguments: unknown argument\n", .{}),
        error.InvalidSize => std.debug.print("invalid arguments: invalid size\n", .{}),
        error.SizeOverflow => std.debug.print("invalid arguments: size overflow\n", .{}),
        error.SizeNotAllowedWithFile => std.debug.print("invalid arguments: --size cannot be combined with --file\n", .{}),
        else => std.debug.print("invalid arguments: {s}\n", .{@errorName(err)}),
    }
}
