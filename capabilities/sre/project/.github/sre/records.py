"""The one reader of files and of git for the report."""
import os
import stat
import subprocess

MAX_BYTES = 5 * 1024 * 1024


class Refused(Exception):
    pass


def read_capped(path):
    """A link is not followed, and a pipe or device cannot make the run wait."""
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise Refused("%s is not a regular file" % path)
        data = stream.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise Refused("%s is too large" % path)
    return data


def git_output(project, *args):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    done = subprocess.run(["git", "-C", str(project), "-c", "log.showSignature=false", *args],
                          capture_output=True, text=True, env=env, timeout=30, check=True)
    return done.stdout.strip()
