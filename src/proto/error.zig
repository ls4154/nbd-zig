const std = @import("std");

const constants = @import("constants.zig");

pub const ProtocolError = error{
    PermissionDenied,
    InputOutput,
    OutOfMemory,
    InvalidArgument,
    NoSpaceLeft,
    Overflow,
    NotSupported,
    Shutdown,
};

pub fn toReplyError(err: ProtocolError) constants.ReplyError {
    return switch (err) {
        error.PermissionDenied => .eperm,
        error.InputOutput => .eio,
        error.OutOfMemory => .enomem,
        error.InvalidArgument => .einval,
        error.NoSpaceLeft => .enospc,
        error.Overflow => .eoverflow,
        error.NotSupported => .enotsup,
        error.Shutdown => .eshutdown,
    };
}

test "map protocol errors to NBD reply errors" {
    try std.testing.expectEqual(constants.ReplyError.eperm, toReplyError(error.PermissionDenied));
    try std.testing.expectEqual(constants.ReplyError.eio, toReplyError(error.InputOutput));
    try std.testing.expectEqual(constants.ReplyError.enomem, toReplyError(error.OutOfMemory));
    try std.testing.expectEqual(constants.ReplyError.einval, toReplyError(error.InvalidArgument));
    try std.testing.expectEqual(constants.ReplyError.enospc, toReplyError(error.NoSpaceLeft));
    try std.testing.expectEqual(constants.ReplyError.eoverflow, toReplyError(error.Overflow));
    try std.testing.expectEqual(constants.ReplyError.enotsup, toReplyError(error.NotSupported));
    try std.testing.expectEqual(constants.ReplyError.eshutdown, toReplyError(error.Shutdown));
}
