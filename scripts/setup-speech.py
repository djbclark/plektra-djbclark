#!/usr/bin/env python3
"""Import speech keys from the environment (or optional .env) into a debug build.

Prefer: secretspec run --profile dev -- python3 scripts/setup-speech.py
Process environment overrides .env. Other speech settings are unchanged unless set.
"""
import subprocess
import sys
from debug_device import arguments, connection


def main():
    parser = arguments(__doc__)
    device, values = connection(parser.parse_args())
    device.speech(values)


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError):
        print('Speech setup failed. Check environment/.env, device connection and debug APK.', file=sys.stderr)
        sys.exit(1)
