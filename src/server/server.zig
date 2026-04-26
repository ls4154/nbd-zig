const std = @import("std");

const config_mod = @import("config.zig");
const connection = @import("connection.zig");
const constants = @import("../proto/constants.zig");
const export_mod = @import("export.zig");
const memory = @import("../storage/memory.zig");
const storage = @import("../storage/storage.zig");

pub fn run(config: config_mod.Config, allocator: std.mem.Allocator) !void {
    var backing = try memory.Device.init(allocator, config.export_info.size, config.read_only);
    defer backing.deinit();

    var export_info = config.export_info;
    export_info.transmission_flags = transmissionFlags(config.read_only);
    try runWithBacking(config.listen_address, export_info, backing.storageDevice());
}

fn runWithBacking(listen_address: std.net.Address, export_info: export_mod.Export, backing: storage.Device) !void {
    var listener = try listen_address.listen(.{
        .reuse_address = true,
    });
    defer listener.deinit();

    std.debug.print("nbd listening on {f}, export size {} bytes, writable {}\n", .{
        listener.listen_address,
        export_info.size,
        !backing.isReadOnly(),
    });

    while (true) {
        var accepted = try listener.accept();
        defer accepted.stream.close();

        connection.handle(accepted.stream, export_info, backing) catch |err| {
            switch (err) {
                error.SoftDisconnect => {},
                else => std.debug.print("nbd connection from {f} ended with {s}\n", .{
                    accepted.address,
                    @errorName(err),
                }),
            }
        };
    }
}

fn transmissionFlags(read_only: bool) u16 {
    var flags = constants.transmission_flags.has_flags;
    if (read_only) flags |= constants.transmission_flags.read_only;
    return flags;
}
