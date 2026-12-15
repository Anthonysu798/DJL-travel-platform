import io
from pathlib import Path
import runpy
import sys
import tempfile
import unittest
import zipfile


class SecretBoundary(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.check = runpy.run_path(str(Path(__file__).resolve().parents[1] / 'integration/bundle-boundary.py'))

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.key = b'0a'*32

    def test_no_output_when_synthetic_key_crosses_a_stream_boundary(self):
        f = io.BytesIO(b'.' * (2**20-3) + self.key + b'.')
        with self.assertRaisesRegex(ValueError, '^Sensitive fixture material found$'):
            self.check['scan_stream'](f, [self.key])

    def test_inspects_decompressed_entries(self):
        path = self.root / 'shop-android-arm64.apk'
        with zipfile.ZipFile(path,'w',zipfile.ZIP_DEFLATED) as package:
            package.writestr('asset', self.key)
        with self.assertRaises(ValueError):
            self.check['scan_zip'](path, [self.key])

    def test_resolves_only_the_isolated_local_state(self):
        state = self.check['runtime_state']
        self.assertEqual(state(self.root,''), self.root/'artifacts/local')
        self.assertEqual(state(self.root,'internal-123'), self.root/'artifacts/local/instances/internal-123')
        for value in ('../parent', 'foo/bar', 'name with space'):
            with self.assertRaises(ValueError):
                state(self.root,value)
        target = self.root/'artifacts/local/instances'
        target.mkdir(parents=True)
        (target/'other').symlink_to(self.root)
        with self.assertRaises(ValueError):
            state(self.root,'other')


if __name__ == '__main__':
    unittest.main()
