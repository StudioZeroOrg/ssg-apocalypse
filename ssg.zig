const std = @import("std");

fn escAlloc(alloc: std.mem.Allocator, s: []const u8) ![]u8 {
    var out = std.ArrayList(u8).init(alloc);
    errdefer out.deinit();
    for (s) |c| switch (c) {
        '&' => try out.appendSlice("&amp;"),
        '<' => try out.appendSlice("&lt;"),
        '>' => try out.appendSlice("&gt;"),
        '"' => try out.appendSlice("&quot;"),
        '\'' => try out.appendSlice("&#39;"),
        else => try out.append(c),
    };
    return out.toOwnedSlice();
}

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const alloc = gpa.allocator();

    var args = try std.process.argsAlloc(alloc);
    defer std.process.argsFree(alloc, args);

    if (args.len < 3) {
        std.log.err("usage: ssg <input.md> <output.html>", .{});
        return;
    }

    const md = try std.fs.cwd().readFileAlloc(alloc, args[1], 10 * 1024 * 1024);
    defer alloc.free(md);

    var html = std.ArrayList(u8).init(alloc);
    defer html.deinit();

    try html.appendSlice(
        "<!doctype html><html><head><meta charset=\"utf-8\">"
        ++ "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
        ++ "<title>SSG Apocalypse</title>"
        ++ "<style>body{font-family:system-ui,Arial,sans-serif;max-width:960px;margin:2rem auto;padding:0 1rem;line-height:1.5}"
        ++ "pre{background:#f6f8fa;padding:1rem;overflow:auto}code{font-family:ui-monospace,monospace}"
        ++ "h1,h2,h3{margin-top:1.2rem}ul{padding-left:1.2rem}</style></head><body>"
    );

    var it = std.mem.splitScalar(u8, md, '\n');
    var in_list = false;
    var in_code = false;
    while (it.next()) |raw| {
        const line = std.mem.trimRight(u8, raw, "\r");

        if (std.mem.eql(u8, line, "```")) {
            if (!in_code) {
                try html.appendSlice("<pre><code>");
                in_code = true;
            } else {
                try html.appendSlice("</code></pre>");
                in_code = false;
            }
            continue;
        }

        if (in_code) {
            const e = try escAlloc(alloc, line);
            defer alloc.free(e);
            try html.appendSlice(e);
            try html.append('\n');
            continue;
        }

        if (line.len == 0) {
            if (in_list) {
                try html.appendSlice("</ul>");
                in_list = false;
            }
            continue;
        }

        if (std.mem.startsWith(u8, line, "### ")) {
            const e = try escAlloc(alloc, line[4..]); defer alloc.free(e);
            try html.writer().print("<h3>{s}</h3>", .{e});
            continue;
        }
        if (std.mem.startsWith(u8, line, "## ")) {
            const e = try escAlloc(alloc, line[3..]); defer alloc.free(e);
            try html.writer().print("<h2>{s}</h2>", .{e});
            continue;
        }
        if (std.mem.startsWith(u8, line, "# ")) {
            const e = try escAlloc(alloc, line[2..]); defer alloc.free(e);
            try html.writer().print("<h1>{s}</h1>", .{e});
            continue;
        }

        if (std.mem.startsWith(u8, line, "- ")) {
            if (!in_list) {
                try html.appendSlice("<ul>");
                in_list = true;
            }
            const e = try escAlloc(alloc, line[2..]); defer alloc.free(e);
            try html.writer().print("<li>{s}</li>", .{e});
            continue;
        }

        if (in_list) {
            try html.appendSlice("</ul>");
            in_list = false;
        }

        const e = try escAlloc(alloc, line);
        defer alloc.free(e);
        try html.writer().print("<p>{s}</p>", .{e});
    }

    if (in_list) try html.appendSlice("</ul>");
    if (in_code) try html.appendSlice("</code></pre>");
    try html.appendSlice("</body></html>");

    try std.fs.cwd().writeFile(.{ .sub_path = args[2], .data = html.items });
    std.log.info("built {s}", .{args[2]});
}
