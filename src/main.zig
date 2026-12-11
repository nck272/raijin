const builtin = @import("builtin");
const raijin = @import("raijin");
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const is_debug = builtin.mode == .debug;
    var allocator = if (is_debug)
        std.heap.SafeAllocator.init(std.heap.page_allocator, .{})
    else
        std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer {
        if (is_debug) {
            const leaks = allocator.deinit();
            if (leaks > 0) std.debug.print("leaks: {d}", .{leaks});
        } else allocator.deinit();
    }

    const alloc = allocator.allocator();
    const io = init.io;
    const shell = init.environ_map.get("SHELL") orelse "/bin/sh";

    const args = init.minimal.args.toSlice(alloc) catch std.process.fatal("Out of memory!", .{});
    defer alloc.free(args);

    const cfg = raijin.parse(args);
    const path = raijin.find(io, alloc, cfg);
    raijin.goto(io, shell, path);
}
