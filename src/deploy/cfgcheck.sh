#!/bin/sh
C=/userdisk/kbuild/linux-5.10.160/.config
echo "== TREE CONFIG =="
grep -E '^CONFIG_(LOCKDEP|DEBUG_LOCK_ALLOC|PROVE_LOCKING|DEBUG_OBJECTS|DEBUG_OBJECTS_WORK|DEBUG_OBJECTS_TIMERS|DEBUG_SPINLOCK|DEBUG_MUTEXES|KASAN|SMP|PREEMPT)=' "$C" 2>/dev/null
echo "== COUNTS =="
grep -c '^CONFIG_LOCKDEP=y' "$C" 2>/dev/null
grep -c '^# CONFIG_LOCKDEP is not set' "$C" 2>/dev/null
echo "== TREE HEADER OFFSET TEST =="
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/userdisk
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
cat > /tmp/off.c <<'EOF'
#include <stdio.h>
#include <stddef.h>
struct work_struct { long data; struct { void *n,*p; } entry; void (*func)(void*); };
int main(void){ return 0; }
EOF
echo skip-c-test
echo "== DONE =="
