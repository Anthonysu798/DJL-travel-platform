import json
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'infra/local'))
from demo_archive import archive_source, package_files, validate_handoff


class SourceHandoffTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.spec = {'source': {'build':'mock-'+'a'*16}, 'number': 896, 'mode':'debug', 'profile':'mock', 'apiPort':4391}
        for directory in ['apps','infra','packages','services','tests','tooling']:
            (self.root/directory).mkdir()
        (self.root/'apps/app.dart').write_text('service')
        (self.root/'infra/gradlew').write_text('run')
        (self.root/'infra/gradlew').chmod(0o755)
        (self.root/'PRD.json').write_text('{}')

    def test_omits_credentials_and_local_state(self):
        for file in ['.env','.env.local','.netrc','key.properties','app.key','test.jks','customer.pem','server.log']:
            (self.root/'apps'/file).write_text('outside')
        (self.root/'apps/private').symlink_to(self.root/'apps/.env')
        (self.root/'apps/developer').symlink_to(self.root/'apps')
        for name in ['node_modules','build','artifacts','coverage','Pods','failures']:
            (self.root/'apps'/name).mkdir()
            (self.root/'apps'/name/'ignore.dart').write_text('ignored')
        self.assertEqual(set(package_files(self.root)), {'apps/app.dart','infra/gradlew','PRD.json'})

    def test_deterministic_portable_archive(self):
        first,second=[self.root/name for name in ['one.tar.gz','two.tar.gz']]
        archive_source(self.root,first,self.spec)
        archive_source(self.root,second,self.spec)
        self.assertEqual(first.read_bytes(),second.read_bytes())
        with self.assertRaises(FileExistsError):
            archive_source(self.root,first,self.spec)
        with tarfile.open(first) as bundle:
            self.assertEqual(json.loads(bundle.extractfile('travel/internal-demo.json').read()),self.spec)
            self.assertTrue(bundle.getmember('travel/infra/gradlew').mode & 0o100)
            for member in bundle:
                self.assertTrue(member.isfile())
                self.assertTrue(member.name.startswith('travel/'))
                self.assertEqual(member.uname,'')

    def test_rejects_unreviewed_state_inside_source(self):
        (self.root/'services/rehearsal.sqlite').write_text('outside')
        with self.assertRaises(ValueError):
            list(package_files(self.root))

    def test_handoff_requires_matching_source_and_all_four_binaries(self):
        with self.assertRaises(ValueError):
            validate_handoff(self.spec, self.spec['source'])
        with self.assertRaises(ValueError):
            validate_handoff({**self.spec,'artifacts':{}}, {'build':'mock-'+'b'*16})


if __name__ == '__main__':
    unittest.main()
