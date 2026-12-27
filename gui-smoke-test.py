#!/usr/bin/python3
"""Run with an isolated display, e.g. xvfb-run -a /usr/bin/python3 gui-smoke-test.py."""

import json
import os
from pathlib import Path
import runpy
import subprocess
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
    # Do not connect the test to an existing desktop instance.
    app.set_flags(app.get_flags() | gui['Gio'].ApplicationFlags.NON_UNIQUE)
    app.register()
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
    window.destroy()
    print('GUI smoke test passed.')
