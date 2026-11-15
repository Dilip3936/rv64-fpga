#ifndef RV64_TEST_ENV_H
#define RV64_TEST_ENV_H

#define TESTNUM x3
#define RVTEST_RV64U
#define RVTEST_RV32U

#define RVTEST_CODE_BEGIN \
    .section .text.init; \
    .balign 4; \
    .option norvc; \
    .option norelax; \
    .globl _start; \
_start:

/* Completion is observed at writeback; no ECALL or privileged startup. */
#define RVTEST_PASS j test_pass
#define RVTEST_FAIL j test_fail
#define RVTEST_CODE_END \
    .globl test_pass; \
    .globl test_fail; \
test_pass: j test_pass; \
test_fail: j test_fail;

#define RVTEST_DATA_BEGIN \
    .balign 16; \
    .globl begin_signature; \
begin_signature:
#define RVTEST_DATA_END \
    .balign 16; \
    .globl end_signature; \
end_signature:

#endif
