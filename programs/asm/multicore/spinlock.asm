# spinlock.asm -- every core enters a lock-protected critical section K times.
#
# The lock is taken with an ll/sc test-and-set loop and released with sw 0.
# Inside the critical section the shared counter is updated with a plain,
# non-atomic lw/addiu/sw, so it is only correct if mutual exclusion holds.
# An `owner` word detects overlap: it must be 0 on entry and still hold this
# core's tag (id+1) before release; any violation increments `errors`.
# Expected (N active cores): counter == N*K, errors == 0, lock == 0, owner == 0.
# Rule for programs: always release the lock before syscall.
# SPMD; core ID from mfc0 $15. Uses only the subset in docs/architecture/isa_scope.md.

.eqv K 100

.data
lock:     .word 0            # 0x10010000  0 = free, 1 = held
counter:  .word 0            # 0x10010004  protected by lock
owner:    .word 0            # 0x10010008  id+1 of the core inside, 0 if none
errors:   .word 0            # 0x1001000C  mutual-exclusion violations seen

.text
main:
    mfc0  $s7, $15           # core ID
    addiu $s6, $s7, 1        # owner tag = id + 1
    la    $s0, lock
    la    $s1, counter
    la    $s3, owner
    la    $s4, errors
    li    $s2, K

acquire:
    ll    $t0, 0($s0)
    bne   $t0, $zero, acquire     # held by someone: spin
    li    $t0, 1
    sc    $t0, 0($s0)
    beq   $t0, $zero, acquire     # lost the race: try again

    # ---- critical section ----
    lw    $t1, 0($s3)
    beq   $t1, $zero, owner_free
    jal   report_error            # someone else is inside
owner_free:
    sw    $s6, 0($s3)             # mark this core as owner

    lw    $t1, 0($s1)             # non-atomic increment
    addiu $t1, $t1, 1
    sw    $t1, 0($s1)

    lw    $t1, 0($s3)
    beq   $t1, $s6, owner_ok
    jal   report_error            # owner changed while inside
owner_ok:
    sw    $zero, 0($s3)
    # ---- end of critical section ----

    sw    $zero, 0($s0)           # release
    addiu $s2, $s2, -1
    bne   $s2, $zero, acquire

    li    $v0, 10
    syscall

# errors++ (best effort: only reached when mutual exclusion is already broken)
report_error:
    lw    $t2, 0($s4)
    addiu $t2, $t2, 1
    sw    $t2, 0($s4)
    jr    $ra
