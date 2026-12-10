# atomic_add.asm -- every core adds 1 to a shared counter K times with ll/sc.
#
# SPMD: all cores run this image; the core ID comes from mfc0 $15 (MARS
# returns 0, so a MARS run behaves as core 0).
# Expected (N active cores): counter == N*K. See programs/expected/multicore/.
# Uses only the ISA subset in docs/architecture/isa_scope.md.

.eqv K 100

.data
counter:  .word 0            # 0x10010000  shared counter
sc_fail:  .space 56          # 0x10010004  sc failures of core i at +4*i (informative)

.text
main:
    mfc0  $s7, $15           # core ID
    la    $s0, counter
    li    $s1, K             # iterations left
    li    $s2, 0             # failed sc count

add_loop:
    ll    $t0, 0($s0)        # read counter, reserve the word
    addiu $t0, $t0, 1
    sc    $t0, 0($s0)        # $t0 = 1 on success, 0 on failure
    beq   $t0, $zero, add_retry
    addiu $s1, $s1, -1
    bne   $s1, $zero, add_loop
    j     finish

add_retry:
    addiu $s2, $s2, 1        # another core wrote the word in between
    j     add_loop

finish:
    la    $t1, sc_fail
    sll   $t2, $s7, 2
    addu  $t1, $t1, $t2
    sw    $s2, 0($t1)        # record this core's failed sc count
    li    $v0, 10            # MARS exit service; RTL treats syscall as done
    syscall
