# Deterministic system-level workload for Task 4.
# All active cores increment the shared word at 0x10010000 K times with LL/SC.
# Expected final counter for 14 cores: 14 * K.

.eqv K 10

.text
main:
    lui   $t0, 0x1001
    addiu $t1, $zero, 1
    addiu $t3, $zero, K

retry:
    ll    $t2, 0($t0)
    addu  $t2, $t2, $t1
    sc    $t2, 0($t0)
    beq   $t2, $zero, retry
    addiu $t3, $t3, -1
    bne   $t3, $zero, retry
    addiu $v0, $zero, 10
    syscall
