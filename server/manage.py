"""Create an operator or reset their password: python -m server.manage USERNAME."""
import argparse
import getpass
import os
from pathlib import Path

from .auth import save_user
from .database import initialize


def main():
    parser = argparse.ArgumentParser(description='Create/update an operator account and revoke their existing sessions.')
    parser.add_argument('username')
    args = parser.parse_args()
    password = getpass.getpass('Password (at least 12 characters): ')
    if password != getpass.getpass('Confirm password: '):
        parser.exit(1, 'Passwords do not match.\n')
    storage = Path(os.environ.get('DATA_DIR', Path(__file__).resolve().parent.parent / 'data')).resolve()
    initialize(storage)
    try:
        save_user(storage, args.username, password)
    except ValueError as error:
        parser.exit(1, f'{error}\n')
    print(f'Account saved for {args.username.strip()}. Existing sessions have been revoked.')


if __name__ == '__main__':
    main()
