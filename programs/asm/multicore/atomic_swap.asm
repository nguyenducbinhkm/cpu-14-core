# atomic_swap.asm -- every core atomically swaps K unique tokens into a shared word.
#
# Core i, round r (r = 1..K) swaps in token T(i,r) = ((i+1) << 16) | r and gets
# the previous value back. Each core accumulates the sum and XOR of the values
# it received. Because every swap is atomic, the values seen form one chain:
#   x_final + sum_i(old_sum[i]) == 0 + sum of all tokens        (mod 2^32)
#   x_final ^ xor_i(old_xor[i]) == 0 ^ xor of all tokens
#   (x_final & 0xFFFF) == K   (the last swap of some core)
# A lost or duplicated swap breaks these. See programs/expected/multicore/.
# SPMD; core ID from mfc0 $15. Uses only the subset in docs/architecture/isa_scope.md.

.eqv K 100

.data
x:        .word 0            # 0x10010000  shared word, initially 0
old_sum:  .space 56          # 0x10010004  core i at +4*i
old_xor:  .space 56          # 0x1001003C  core i at +4*i

.text
main:
    mfc0  $s7, $15           # core ID
    la    $s0, x
    addiu $s3, $s7, 1
    sll   $s3, $s3, 16       # token base = (id+1) << 16
    li    $s1, 0             # round r
    li    $s4, 0             # sum of received values
    li    $s5, 0             # xor of received values

next_round:
    addiu $s1, $s1, 1
    or    $s6, $s3, $s1      # token T(id, r)

swap_retry:
    ll    $t0, 0($s0)        # previous value
    addu  $t1, $s6, $zero
    sc    $t1, 0($s0)        # try to store the token
    beq   $t1, $zero, swap_retry

    addu  $s4, $s4, $t0
    xor   $s5, $s5, $t0
    li    $t2, K
    bne   $s1, $t2, next_round

    sll   $t3, $s7, 2
    la    $t1, old_sum
    addu  $t1, $t1, $t3
    sw    $s4, 0($t1)
    la    $t1, old_xor
    addu  $t1, $t1, $t3
    sw    $s5, 0($t1)
    li    $v0, 10
    syscall
