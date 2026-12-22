"""Run a command on a pseudo-terminal: pty_run.py [EXPECT SEND]... -- COMMAND..."""

import os
import pty
import select
import sys
import time

TIMEOUT = 20


def read_some(fd, deadline):
    if not select.select([fd], [], [], max(0, deadline - time.time()))[0]:
        sys.exit("pty_run: timed out")
    try:
        return os.read(fd, 1024)
    except OSError:
        return b""


def main(argv):
    split = argv.index("--")
    steps, command = argv[:split], argv[split + 1 :]
    pid, fd = pty.fork()
    if pid == 0:
        os.execvp(command[0], command)
    deadline = time.time() + TIMEOUT
    seen, start = b"", 0
    for expect, send in zip(steps[::2], steps[1::2]):
        while expect.encode() not in seen[start:]:
            chunk = read_some(fd, deadline)
            if not chunk:
                sys.stdout.buffer.write(seen)
                sys.exit("pty_run: ended before " + repr(expect))
            seen += chunk
        start = len(seen)
        os.write(fd, send.encode())
    while chunk := read_some(fd, deadline):
        seen += chunk
    sys.stdout.buffer.write(seen)
    sys.stdout.flush()
    sys.exit(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]) & 0xFF)


main(sys.argv[1:])
