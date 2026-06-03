const std = @import("std");
const nbd = @import("nbd");

pub fn main(init: std.process.Init) !u8 {
    var args = try std.process.Args.Iterator.initAllocator(init.minimal.args, init.gpa);
    defer args.deinit();

    _ = args.skip();

    var argv: std.ArrayList([]const u8) = .empty;
    defer argv.deinit(init.gpa);
    while (args.next()) |arg| {
        try argv.append(init.gpa, arg);
    }

    const config = nbd.cli.parse(argv.items) catch |err| switch (err) {
        error.HelpRequested => {
            nbd.cli.printUsage();
            return 0;
        },
        else => {
            printParseError(err);
            return 1;
        },
    };

    nbd.server.run(init.io, config) catch |err| {
        std.debug.print("nbd server failed: {s}\n", .{@errorName(err)});
        return 1;
    };
    return 0;
}

fn printParseError(err: anyerror) void {
    switch (err) {
        error.MissingValue => std.debug.print("invalid arguments: missing value\n", .{}),
        error.UnknownArgument => std.debug.print("invalid arguments: unknown argument\n", .{}),
        error.FileRequired => std.debug.print("invalid arguments: --file is required\n", .{}),
        else => std.debug.print("invalid arguments: {s}\n", .{@errorName(err)}),
    }
}
