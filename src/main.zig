const std = @import("std");
const nbd = @import("nbd");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();

    const allocator = gpa.allocator();
    const argv = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, argv);

    const config = nbd.cli.parse(argv[1..]) catch |err| switch (err) {
        error.HelpRequested => {
            nbd.cli.printUsage();
            return;
        },
        else => return err,
    };

    try nbd.server.run(config, allocator);
}
