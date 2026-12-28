# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
module vessels.covenant

import nil.std.core
import nil.std.io
import nil.std.system
import nil.std.text

# The Linux adapter holds the installation lock across preview, validation
# and publication. Only this unit changes the durable selector.
struct selector
    generation: i64
    highest: i64
    active: text
    history: text
    receipt: text
end struct

fn number(n: i64) -> text
    return Convert.i64_to_text(n)
end fn

fn natural(value: text) -> i64
    if value.len() > 10 then return -1 end if
    let n = Convert.try_to_i64(value).unwrap_or(-1)
    if number(n) != value or n < 0 or n > 2147483647 then return -1 end if
    return n
end fn

fn digest(value: text) -> bool
    if value.len() != 64 then return false end if
    let mut i: i64 = 0
    while i < 64
        let c = byte_at(value, i)
        if not ((c >= 48 and c <= 57) or (c >= 97 and c <= 102)) then return false end if
        i = i + 1
    end while
    return true
end fn

fn octets(value: text) -> array<u8>
    let data: array<u8> = []
    let mut i: i64 = 0
    while i < value.len()
        data.push(byte_at(value, i) as u8)
        i = i + 1
    end while
    return data
end fn

fn hash(value: text) -> text
    return sha256_hex(octets(value)).unwrap_or("")
end fn

fn body(state: selector, policy: text) -> text
    return "covenant-state-1 " + policy + " " + number(state.generation) + " " +
        number(state.highest) + " " + state.active + " " + state.history + " " + state.receipt
end fn

fn valid_history(value: text) -> bool
    if value == "-" then return true end if
    let parts = split_n(value, ",", 5)
    if parts.length() < 1 or parts.length() > 4 then return false end if
    for part in parts
        if not digest(part) then return false end if
    end for
    return true
end fn

fn load_state(path: text, policy: text) -> Result<selector, text>
    let raw = read_regular_bytes(path, 1024)
    if raw.is_error() then return Result.Error("missing selector") end if
    let data = raw.unwrap()
    for value in data
        if value < 32 or value > 126 then return Result.Error("invalid selector bytes") end if
    end for
    let wire = from_bytes(data)
    let fields = split_n(wire, " ", 9)
    if fields.length() != 8 then return Result.Error("malformed selector") end if
    let state = selector { generation: natural(fields.get(2).unwrap()), highest: natural(fields.get(3).unwrap()),
        active: fields.get(4).unwrap(), history: fields.get(5).unwrap(), receipt: fields.get(6).unwrap() }
    let payload = body(state, policy)
    let seal = hash(payload)
    if not digest(seal) or payload + " " + seal != wire or not valid_history(state.history) then
        return Result.Error("selector or policy changed")
    end if
    if state.generation == 0 then
        if state.highest != 0 or state.active != "-" or state.history != "-" or state.receipt != "-" then
            return Result.Error("invalid initial selector")
        end if
    else if state.generation < 1 or state.highest < 1 or not digest(state.active) or not digest(state.receipt) then
        return Result.Error("invalid selector state")
    end if
    return Result.Ok(state)
end fn

fn store_state(path: text, policy: text, state: selector, replace: bool) -> bool
    let payload = body(state, policy)
    let seal = hash(payload)
    if not digest(seal) then return false end if
    return write_bytes_durable(path, octets(payload + " " + seal), replace).unwrap_or(false)
end fn

fn push_history(state: selector) -> text
    if state.active == "-" then return "-" end if
    let mut value = state.active
    if state.history != "-" then
        let old = split_n(state.history, ",", 5)
        let mut i: i32 = 0
        while i < old.length() and i < 3
            value = value + "," + old.get(i).unwrap()
            i = i + 1
        end while
    end if
    return value
end fn

fn exec_anomalous_vessels_covenant_transition(state: selector, policy: text, action: text,
        target: text, sequence: i64) -> Result<selector, text>
    if not digest(target) or sequence < 1 or state.generation >= 2147483647 then
        return Result.Error("invalid transition")
    end if
    let mut trail = "-"
    let mut highest = state.highest
    if action == "update" then
        if sequence <= state.highest then return Result.Error("release sequence already used") end if
        trail = push_history(state)
        highest = sequence
    else if action == "rollback" then
        let past = split_n(state.history, ",", 5)
        let mut i: i32 = 0
        while i < past.length() and past.get(i).unwrap() != target
            i = i + 1
        end while
        if i == past.length() or sequence >= state.highest then
            return Result.Error("not a retained generation")
        end if
        # Older recovery points survive. A skipped, damaged generation
        # must not immediately become the next default rollback target.
        i = i + 1
        while i < past.length()
            if trail == "-" then trail = past.get(i).unwrap()
            else trail = trail + "," + past.get(i).unwrap()
            end if
            i = i + 1
        end while
    else
        return Result.Error("unknown action")
    end if
    let ticket = hash("covenant-plan-1 " + body(state, policy) + " " + action + " " + target + " " + number(sequence))
    if not digest(ticket) then return Result.Error("plan hash unavailable") end if
    return Result.Ok(selector { generation: state.generation + 1, highest: highest,
        active: target, history: trail, receipt: ticket })
end fn

fn refuse(message: text) -> i32
    write_error("covenant: " + message + "\n")
    return 1
end fn

# Copy the measured bytes from one bounded descriptor. Never reopen the
# source by pathname after checking it. A dash is permitted for metadata
# where the host verifies a detached signature on the resulting copy.
fn ingest() -> i32
    let bound = natural(arg(3))
    if bound < 1 or bound > 536870912 then return refuse("invalid size") end if
    let observed = read_rooted_snapshot(arg(1), arg(2), bound)
    if observed.is_error() then return refuse("missing or unsafe release input") end if
    let item = observed.unwrap()
    if not digest(item.sha256) or (arg(4) != "-" and (item.sha256 != arg(4) or item.content.len() != bound)) then
        return refuse("object digest or size mismatch")
    end if
    if arg(5) != "-" and not write_bytes_durable(arg(5), item.content, false).unwrap_or(false) then
        return refuse("could not persist object")
    end if
    println(item.sha256)
    return 0
end fn

fn main() -> i32
    if arg_count() == 6 and arg(0) == "ingest" then return ingest() end if
    if arg_count() < 3 or not digest(arg(2)) then return refuse("expected selector and policy digest") end if
    let command = arg(0)
    let path = arg(1)
    let policy = arg(2)
    if command == "init" and arg_count() == 3 then
        let initial = selector { generation: 0, highest: 0, active: "-", history: "-", receipt: "-" }
        if not store_state(path, policy, initial, false) then return refuse("could not create selector") end if
        return 0
    end if
    let current = load_state(path, policy)
    if current.is_error() then return refuse(current.unwrap_error()) end if
    let state = current.unwrap()
    if command == "show" and arg_count() == 3 then
        println(body(state, policy))
        return 0
    end if
    if not ((command == "preview" and arg_count() == 6) or (command == "commit" and arg_count() == 7)) then
        return refuse("unknown selector request")
    end if
    let next = exec_anomalous_vessels_covenant_transition(state, policy, arg(3), arg(4), natural(arg(5)))
    if next.is_error() then return refuse(next.unwrap_error()) end if
    let approved = next.unwrap()
    if command == "commit" then
        if approved.receipt != arg(6) then return refuse("stale or unapproved transition") end if
        if not store_state(path, policy, approved, true) then
            return refuse("uncertain publication, inspect the selector before retrying")
        end if
    end if
    println(approved.receipt)
    return 0
end fn
