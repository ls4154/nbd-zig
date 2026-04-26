pub const memory = @import("memory.zig");
pub const storage = @import("storage.zig");

pub const Device = storage.Device;
pub const Error = storage.Error;

test {
    _ = memory;
    _ = storage;
}
