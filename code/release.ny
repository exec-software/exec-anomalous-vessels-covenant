# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
module vessels.covenant.release

import nil.std.core
import nil.std.io
import nil.std.system
import nil.std.text

struct prior_row
    key: text
    size: text
    digest: text
    encoded: text
end struct

fn refuse(reason: text) -> i32
    write_error("covenant-pack: " + reason + "\n")
    return 1
end fn

fn save(path: text, data: array<u8>) -> bool
    return write_bytes_durable(path, data, false).unwrap_or(false)
end fn

# Capture fixed inputs into a private directory. The host authenticates
# this exact copy and invokes the plan rite before we parse a single row.
fn capture(root: text, work: text) -> i32
    let source = inspect_rooted_directory(root)
    if source.is_error() then return refuse("cannot open signed base") end if
    let identity = source.unwrap().identity
    let body = read_verified_rooted_snapshot(root, identity, "manifest", 65536)
    let sig = read_verified_rooted_snapshot(root, identity, "manifest.sig", 64)
    if body.is_error() or sig.is_error() then return refuse("cannot read bounded base files") end if
    if sig.unwrap().content.len() != 64 then return refuse("invalid base signature length") end if
    if not save(work + "/base", body.unwrap().content) or not save(work + "/base.sig", sig.unwrap().content) then
        return refuse("cannot stage base")
    end if
    return 0
end fn

fn inherited(path: text) -> Result<array<prior_row>, text>
    let rows: array<prior_row> = []
    if path == "-" then return Result.Ok(rows) end if
    let data = read_regular_bytes(path, 65536)
    if data.is_error() then return Result.Error("cannot read verified base") end if
    let source = try_from_bytes(data.unwrap())
    if source.is_error() then return Result.Error("invalid verified base") end if
    let lines = split_n(source.unwrap(), "\n", 131)
    if lines.length() < 3 or lines.length() > 130 then return Result.Error("invalid base row count") end if
    let mut i: i32 = 1
    while i < lines.length() - 1
        let line = lines.get(i).unwrap()
        let fields = split_n(line, " ", 7)
        if fields.length() != 6 then return Result.Error("invalid base row") end if
        let key = fields.get(0).unwrap() + " " + fields.get(1).unwrap() + " " +
            fields.get(2).unwrap() + " " + fields.get(5).unwrap()
        rows.push(prior_row { key: key, size: fields.get(3).unwrap(), digest: fields.get(4).unwrap(), encoded: line })
        i = i + 1
    end while
    return Result.Ok(rows)
end fn

# Only component identifiers from a recipe are eligible as input filenames.
# The final graph and version policy are checked by the independently built rite.
fn safe_name(name: text) -> bool
    if name.len() < 1 or name.len() > 64 or name == "recipe" then return false end if
    let mut i: i64 = 0
    while i < name.len()
        let ch = byte_at(name, i)
        if ch < 97 or ch > 122 then
            if i == 0 or (ch != 45 and (ch < 48 or ch > 57)) then return false end if
        end if
        i = i + 1
    end while
    return true
end fn

fn known(digests: array<text>, digest: text) -> bool
    for item in digests
        if item == digest then return true end if
    end for
    return false
end fn

fn build_release(root: text, output: text, prior: array<prior_row>) -> i32
    let source = inspect_rooted_directory(root)
    if source.is_error() then return refuse("cannot open input") end if
    let identity = source.unwrap().identity
    let listing = list_verified_rooted_directory(root, identity, "", 129)
    if listing.is_error() then return refuse("cannot list bounded input") end if
    let files = listing.unwrap()
    let raw = read_verified_rooted_snapshot(root, identity, "recipe", 65536)
    if raw.is_error() then return refuse("missing or oversized recipe") end if
    let data = raw.unwrap().content
    for octet in data
        let ch = octet as i64
        if ch != 10 and (ch < 32 or ch > 126) then return refuse("recipe must use printable ASCII and LF") end if
    end for
    let lines = split_n(from_bytes(data), "\n", 131)
    if lines.length() < 3 or lines.length() > 130 or lines.get(lines.length() - 1).unwrap() != "" then
        return refuse("expected 1 to 128 packages with final LF")
    end if
    let mut manifest = lines.get(0).unwrap() + "\n"
    let mut used: i64 = 1
    let digests: array<text> = []
    for row in prior
        digests.push(row.digest)
    end for
    let mut i: i32 = 1
    while i < lines.length() - 1
        let line = lines.get(i).unwrap()
        let fields = split_n(line, " ", 5)
        if fields.length() != 4 then return refuse("expected four fields per recipe row") end if
        let name = fields.get(0).unwrap()
        if not safe_name(name) then return refuse("invalid or reserved component name") end if
        let mut matched: i64 = -1
        let mut j: i64 = 0
        while j < prior.len()
            if prior[j].key == line then matched = j end if
            j = j + 1
        end while
        let mut supplied = false
        for entry in files
            if entry.name == name then supplied = true end if
        end for
        if not supplied then
            if matched < 0 then return refuse("missing object for " + name) end if
            manifest = manifest + prior[matched].encoded + "\n"
        else
            used = used + 1
            let observed = read_verified_rooted_snapshot(root, identity, name, 536870912)
            if observed.is_error() then return refuse("unreadable object for " + name) end if
            let item = observed.unwrap()
            if item.content.len() == 0 then return refuse("empty object for " + name) end if
            let size = Convert.i64_to_text(item.content.len())
            if matched >= 0 and (item.sha256 != prior[matched].digest or size != prior[matched].size) then
                return refuse("unchanged package differs from base for " + name)
            end if
            if not known(digests, item.sha256) then
                if not save(output + "/objects/" + item.sha256, item.content) then return refuse("cannot publish object") end if
                digests.push(item.sha256)
            end if
            manifest = manifest + name + " " + fields.get(1).unwrap() + " " + fields.get(2).unwrap() +
                " " + size + " " + item.sha256 + " " + fields.get(3).unwrap() + "\n"
        end if
        if manifest.len() > 65536 then return refuse("oversized manifest") end if
        i = i + 1
    end while
    if used != files.len() then return refuse("unexpected input entry") end if
    if not save(output + "/manifest", to_bytes(manifest)) then return refuse("cannot publish manifest") end if
    return 0
end fn

fn main() -> i32
    if arg_count() == 3 and arg(0) == "capture" then return capture(arg(1), arg(2)) end if
    if arg_count() != 4 or arg(0) != "build" then return refuse("use scripts/pack.sh") end if
    let prior = inherited(arg(3))
    if prior.is_error() then return refuse(prior.unwrap_error()) end if
    return build_release(arg(1), arg(2), prior.unwrap())
end fn
