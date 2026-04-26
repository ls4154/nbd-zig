const std = @import("std");

pub const cli = @import("cli/args.zig");
pub const proto = @import("proto/mod.zig");
pub const server = @import("server/mod.zig");
pub const storage = @import("storage/mod.zig");

pub fn bufferedPrint() !void {
    var stdout_buffer: [1024]u8 = undefined;
    var stdout_writer = std.fs.File.stdout().writer(&stdout_buffer);
    const stdout = &stdout_writer.interface;

    try stdout.print("NBD protocol module loaded. Run `zig build test` to run the tests.\n", .{});

    try stdout.flush();
}

test {
    std.testing.refAllDecls(cli);
    std.testing.refAllDecls(proto);
    std.testing.refAllDecls(server);
    std.testing.refAllDecls(storage);
}
