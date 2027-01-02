#!/usr/bin/python3
"""Run with an isolated display, e.g. xvfb-run -a /usr/bin/python3 gui-smoke-test.py."""

import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import time


def run(*args):
    return subprocess.run(args, check=True, text=True, stdout=subprocess.PIPE).stdout


def wait_until(condition):
    deadline = time.monotonic() + 45
    while not condition():
        if time.monotonic() > deadline:
            raise TimeoutError('GUI test stalled')
        context.iteration(False)
        time.sleep(0.005)


# Never register the production application ID on the desktop session bus.
if sys.argv[1:] != ['--private-bus']:
    sys.exit(subprocess.call(['dbus-run-session', '--', sys.executable, __file__, '--private-bus']))

with tempfile.TemporaryDirectory(prefix='resolve gui ') as home:
    root = Path(home)
    os.environ.update(HOME=home, XDG_CONFIG_HOME=str(root / 'config'),
                      XDG_DATA_HOME=str(root / '.local/share'), GTK_A11Y='none')
    run('bash', Path(__file__).with_name('install.sh'), '--edition', 'both', '--gui', '--no-nautilus')
    assert not (root / '.local/share/nautilus').exists()
    run('desktop-file-validate', next(root.rglob('*.desktop')))
    clip = root / 'Test clip.mp4'
    run('ffmpeg', '-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=640x480:duration=1',
        '-c:v', 'libx264', clip)
    gui = runpy.run_path(str(root / '.local/bin/resolve-convert-gui'))
    app = gui['Application']()
    app.register()
    assert not app.get_is_remote()
    window = gui['Window'](app)
    window.present()
    context = gui['GLib'].MainContext.default()
    window.add_paths([clip, clip])
    wait_until(lambda: window.ready and not window.scans)
    assert len(window.rows) == 1
    assert 'copy' in window.codec.keys
    window.edition.select('free')
    assert 'copy' not in window.codec.keys and 'h264' not in window.proxy_codec.keys
    window.height.select('360')
    window.start()
    wait_until(lambda: not window.running)
    assert window.status.get_label().startswith('1 completed'), window.rows[clip].result.get_tooltip_text()
    info = json.loads(run('ffprobe', '-v', 'error', '-of', 'json', '-show_entries',
                          'stream=codec_name,height', root / 'Proxy/Test clip.mov'))
    assert info['streams'][0] == {'codec_name': 'prores', 'height': 360}
    window.start()
    wait_until(lambda: not window.running)
    assert '1 skipped' in window.status.get_label()
    run('bash', Path(__file__).with_name('install.sh'), '--edition', 'both', '--gui')
    scripts = root / '.local/share/nautilus/scripts'
    binary = root / '.local/bin/resolve-convert'
    binary.rename(binary.with_suffix('.real'))
    # Hold the first worker so the next launch must join a running queue.
    binary.write_text('''#!/bin/bash
if [[ $1 == --progress-lines ]]; then
    echo "$*" >> "$HOME/jobs"
    while [[ -e "$HOME/hold" ]]; do sleep 0.05; done
fi
exec "$HOME/.local/bin/resolve-convert.real" "$@"
''')
    binary.chmod(0o755)

    def launch(executable, *names):
        with subprocess.Popen([executable, *names], cwd=root) as proc:
            wait_until(lambda: proc.poll() is not None)
            assert proc.returncode == 0

    hold = root / 'hold'
    jobs = root / 'jobs'
    hold.touch()
    for name in ['Studio clip.mp4', 'Free clip.mp4', 'Staged.mp4']:
        (root / name).write_bytes(clip.read_bytes())
    launch(binary.with_name('resolve-convert-gui'), 'Staged.mp4')
    wait_until(lambda: not window.scans)
    assert not window.running and len(window.rows) == 2
    launch(scripts / 'Convert MP4 to MOV', 'Studio clip.mp4')
    wait_until(jobs.exists)
    launch(scripts / 'Free - Convert MP4 to MOV and generate Proxy from Master', 'Free clip.mp4')
    assert window.running and len(window.pending) == 1 and len(app.get_windows()) == 1
    assert len(jobs.read_text().splitlines()) == 1
    hold.unlink()
    wait_until(lambda: not window.running)
    assert window.status.get_label().startswith('2 completed'), window.status.get_label()
    first, second = jobs.read_text().splitlines()
    assert '--edition studio' in first and '--edition free' in second and '--master-proxy' in second
    assert not (root / 'Staged.mov').exists() and not (root / 'Proxy/Studio clip.mov').exists()
    assert (root / 'Proxy/Free clip.mov').is_file()
    (root / 'Share.mov').write_bytes((root / 'Studio clip.mov').read_bytes())
    launch(scripts / 'Convert MOV to MP4', 'Share.mov')
    wait_until(lambda: not window.running)
    assert (root / 'Share.mp4').is_file()
    hold.touch()
    launch(scripts / 'Generate Proxy from MOV', 'Share.mov')
    wait_until(lambda: len(jobs.read_text().splitlines()) == 3)
    launch(scripts / 'Convert MP4 to MOV', 'Staged.mp4')
    window.cancel()
    wait_until(lambda: not window.running)
    assert not window.pending and len(jobs.read_text().splitlines()) == 3
    assert window.status.get_label().startswith('Cancelled')
    window.destroy()
    print('GUI smoke test passed.')
