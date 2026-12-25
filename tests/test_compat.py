# SPDX-License-Identifier: GPL-3.0-only
"""Run from the project root with python3 -m unittest discover -s tests."""
import unittest
from unittest.mock import patch
import subprocess
import compat

PALETTE = '[General]\nColorScheme=Old\n[Icons]\nTheme=old\n'


class DetectionTests(unittest.TestCase):
    def test_package_versions(self):
        for raw, expected in [('plasma-workspace 6.8.4-1.1',(6,8,4)),
                              ('4:7.0.2-1ubuntu1',(7,0,2)),('8.1',(8,1,0)),('',())]:
            self.assertEqual(compat.version(raw),expected)

    def test_probe_timeout(self):
        with patch('compat.sp.run',side_effect=subprocess.TimeoutExpired('tool',4)):
            self.assertEqual(compat.query('tool'),'')

    def test_matrix(self):
        for plasma, qt, mode in [
            ('6.8.4','6.12.1','full'),('6.8.5','6.8','full'),('6.8.4','6.7','theme'),
            ('6.7','6.10','theme'),('6.9','6.12','theme'),('6.10','6.12','theme'),
            ('6.8','7.0','assets'),('7.0','7.0','assets'),('8.0','8.0','assets'),
            ('7.0','','assets'),('','6.12','assets'),('','','assets')]:
            with self.subTest(plasma=plasma,qt=qt):
                self.assertEqual(compat.select(compat.version(plasma),compat.version(qt)).mode,mode)

    def test_degraded_modes(self):
        for major in (7,8):
            self.assertTrue(compat.select((major,0,0),(6,12,0),globals_text=PALETTE).portable)
            for text in ('',PALETTE+'[Icons]\nTheme=second\n',PALETTE+'Key[$i]=x\n'):
                self.assertTrue(compat.select((major,0,0),(major,0,0),globals_text=text).assets)
        self.assertTrue(compat.select((6,8,4),(6,12,0),assets_only=True).assets)

    def test_runtime_probes(self):
        for plasma, qt, missing, mode in [
            ((6,8,4),(6,12,1),[], 'full'),((6,8,4),(6,12,1),['QML'], 'theme'),
            ((7,0,0),(7,0,0),[], 'portable'),((8,0,0),(),[], 'assets')]:
            with patch('compat.plasma_version',return_value=plasma), \
                 patch('compat.qt_info',return_value=(qt,'','')), \
                 patch('compat.full_problems',return_value=missing) as checks:
                plan = compat.detect('',globals_text=PALETTE)
                self.assertEqual(plan.mode,mode)
                self.assertEqual(checks.called,plasma[:2]==(6,8))

    def test_linked_qt_precedence(self):
        def output(tool,*args):
            if tool=='readelf':
                return 'Shared library: [libQt7Core.so.7]'
            if args[-1]=='QT_VERSION':
                return '7.1.2' if tool=='qmake7' else '6.12.1'
            return ''
        with patch('compat.shutil.which',side_effect=lambda tool:tool), patch('compat.query',side_effect=output):
            self.assertEqual(compat.qt_info('plasmashell',(7,0,0))[0],(7,1,2))


if __name__=='__main__':
    unittest.main()
