# atomic_and.asm -- every core atomically clears its own bit of a shared word, K times.
#
# `flags` starts at 0xFFFFFFFF; core i ANDs it with ~(1 << i). With a
# non-atomic read-modify-write another core's cleared bit could be restored;
# with ll/sc every clear survives.
# Expected (N active cores): flags == 0xFFFFFFFF & ~((1 << N) - 1).
# SPMD; core ID from mfc0 $15. Uses only the subset in docs/architecture/isa_scope.md.

.eqv K 100

.data
flags:    .word 0xFFFFFFFF   # 0x10010000  shared word

.text
main:
    mfc0  $s7, $15           # core ID
    la    $s0, flags
    li    $s1, K
    # bit mask = 1 << id, built with a loop because sllv is not in the subset
    li    $s2, 1
    addu  $t3, $s7, $zero
mask_loop:
    beq   $t3, $zero, mask_done
    sll   $s2, $s2, 1
    addiu $t3, $t3, -1
    j     mask_loop
mask_done:
    nor   $s2, $s2, $zero    # $s2 = ~(1 << id)

and_loop:
    ll    $t0, 0($s0)
    and   $t0, $t0, $s2
    sc    $t0, 0($s0)
    beq   $t0, $zero, and_loop
    addiu $s1, $s1, -1
    bne   $s1, $zero, and_loop

    li    $v0, 10
    syscall
