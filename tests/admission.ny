# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
module tests.covenant_admission

import nil.std.core
import nil.std.io
import nil.std.system
import nil.std.text
import anomalous.admission
import anomalous.covenant
import anomalous.warrant

# In-process host fixture. Only the test supplies simulated attendance,
# the monotonic clock and a principal. Never treat client arguments as grants.
fn main() -> i32
    if arg_count() != 3 then return 2 end if
    let data = read_regular_bytes(arg(0), 65536).unwrap()
    let source = try_from_bytes(data).unwrap()
    let generation = Convert.try_to_i64(arg(1)).unwrap()
    let plan = arg(2)
    let subject = admission_subject { principal_id: "operator", session_id: "session-1",
        actor: actor_agent, context_id: "packages", instance_id: "assistant",
        target_id: "example", target_generation: generation }
    let unattended = covenant_update_issue(source, subject, plan, true, 10, 30)
    if covenant_update_consume(unattended.grant, source, subject, plan, 11, false).allowed then return 1 end if
    let issued = covenant_update_issue(source, subject, plan, true, 12, 30)
    if not issued.verdict.allowed then return 1 end if
    if not covenant_update_consume(issued.grant, source, subject, plan, 13, true).allowed then return 1 end if
    if covenant_update_consume(issued.grant, source, subject, plan, 14, true).allowed then return 1 end if
    println("Checked one attended approval for the exact plan and refused replay")
    return 0
end fn
