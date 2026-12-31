"""After a local commit, let the installed app verify an opted-in Codex connection."""
import json
import os
from pathlib import Path
import subprocess
import sys

APP = Path('/Applications/景匣.app/Contents')
SYNCED = '已生成 Codex 日夜配色，需在景匣连接或手动导入。'
RETRY = 'Codex 暂未核对，请在景匣的「应用连接」重试。'


def operation(command, result):
    if command in ('apply', 'wear', 'switch', 'use-world'):
        if 'codex' in (result.get('targets') or []):
            return 'repeat' if result.get('changed') == [] else 'apply'
        if '应用配色' in (result.get('cleared') or []):
            return 'check'
    if command == 'undo' and 'codex' in (result.get('restoredTargets') or []):
        return 'check'
    if command == 'off':
        return 'check'
    return None


def installed():
    # The manager already connects after it receives the transaction result.
    # Source checkouts, previews, alternative homes and skills must never
    # inherit a user's accessibility approval by calling a copy of Scene.
    if (sys.platform != 'darwin' or os.geteuid() == 0 or
            os.environ.get('SCENEPACK_MANAGER_CONNECT') == '1' or
            Path(__file__).resolve() != APP / 'Resources/Engine/companion.py'):
        return False
    import pwd
    account = Path(pwd.getpwuid(os.getuid()).pw_dir)
    return (os.geteuid() == os.getuid() and Path.home() == account and
            Path(os.environ.get('CFFIXED_USER_HOME', account)) == account and
            (APP / 'MacOS/Scene').resolve() == APP / 'MacOS/Scene')


def invoke(action):
    if not installed():
        return 'skipped', ''
    try:
        r = subprocess.run([str(APP / 'MacOS/Scene'), '--sync-codex', action],
                           stdin=subprocess.DEVNULL, capture_output=True, timeout=55)
        data = json.loads(r.stdout)
        if r.returncode == 0 and isinstance(data, dict):
            status, text = data.get('state'), data.get('message')
            if status in ('skipped', 'verified', 'unchanged', 'restored', 'attention') and isinstance(text, str):
                return status, text[:240]
    except (OSError, ValueError, subprocess.TimeoutExpired):
        pass
    return 'attention', RETRY


def project(command, result):
    action = operation(command, result)
    if not action:
        return
    state, message = invoke(action)
    if state == 'skipped':
        return
    result['codexStatus'] = state
    text = result.get('message', '').replace(SYNCED, '')
    if state == 'attention':
        result['codexWarning'] = message or RETRY
        message = result['codexWarning']
    result['message'] = (text + ' ' + message).strip()
