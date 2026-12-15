"""Synthetic tests of the internal handoff and its local launcher."""
from pathlib import Path
import json
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'infra/local'))
import demo


class HandoffTests(unittest.TestCase):
    def setUp(self):
        self.build = {'build': 'mock-' + '1'*16}
        self.spec = {'source': self.build, 'number': 123, 'profile': 'mock', 'mode': 'debug', 'apiPort': 4391}

    def test_refuses_ambiguous_runtime(self):
        for change in [{'apiPort':4300}, {'apiPort':3091}, {'apiPort':True}, {'profile':'sandbox'},
                       {'number':0}, {'number':'12'}, {'mode':'release'}, {'source':{'build':'production'}}]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                demo.validate({**self.spec, **change})

    def test_isolates_runtime_and_secrets(self):
        hostile = dict(PATH='/usr/bin', DATABASE_URL='other', PGPORT='55439', DJL_INSTANCE='other',
                       DJL_MEDIA_BUCKET='other', DJL_STAFF_ORIGIN='https://foreign.invalid',
                       DJL_TRUST_PROXY='1', DJL_STRIPE_SECRET_KEY='unused', NODE_OPTIONS='external',
                       NEXT_PUBLIC_DJL_SANDBOX='1', DJL_PAYMENT_MODE='stripe', DJL_TRAVEL_MODE='duffel',
                       DJL_MEDIA_ORIGIN='https://foreign.invalid', DJL_LISTEN_HOST='0.0.0.0')
        env = demo.environment(self.spec, hostile, offline=True)
        self.assertEqual(env['DJL_INSTANCE'], 'internal-123')
        self.assertEqual(env['DJL_LOCAL_API_PORT'], '4391')
        self.assertEqual(env['DJL_TRAVEL_MODE'], 'mock')
        self.assertEqual(env['DJL_PAYMENT_MODE'], 'mock')
        self.assertEqual(env['npm_config_offline'], 'true')
        self.assertEqual(set(env) & set(hostile), {'PATH','DJL_INSTANCE','DJL_TRAVEL_MODE','DJL_PAYMENT_MODE'})

    def test_only_full_local_capability_and_payment_pair(self):
        capabilities = dict(profile='mock', flights=True, stays=True, cars=True, counterRentals=False)
        demo.verify_profile(capabilities, {'provider':'mock'})
        for cap, payment in [({'flights':False},{}),({'stays':1},{}),({'counterRentals':True},{}),
                             ({'profile':'sandbox'},{}),({}, {'provider':'stripe'}),({}, {'publishableKey':'test'})]:
            with self.subTest(cap=cap,payment=payment), self.assertRaises(ValueError):
                demo.verify_profile({**capabilities,**cap}, {'provider':'mock',**payment})

    def test_prepared_source_requires_matching_record(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            with self.assertRaises(ValueError):
                demo.assert_prepared(folder, self.spec)
            demo.mark_prepared(folder, self.spec)
            demo.assert_prepared(folder, self.spec)
            with self.assertRaises(ValueError):
                demo.assert_prepared(folder, {**self.spec, 'number':124})

    def test_start_preserves_existing_fixture_bookings(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder).resolve()
            (root / demo.RECORD).write_text(json.dumps(self.spec))
            state = root / 'artifacts/local/instances/internal-123'
            state.mkdir(parents=True)
            demo.mark_prepared(state, self.spec)
            with (patch.object(demo, 'ROOT', root),
                  patch.object(sys, 'argv', ['demo.py','start']),
                  patch.object(demo.os, 'umask'),
                  patch.object(demo.socket, 'socket') as socket,
                  patch.object(demo, 'check') as check,
                  patch.object(demo.subprocess, 'check_output', return_value=json.dumps(self.build)),
                  patch.object(demo.subprocess,'run') as run):
                socket.return_value.__enter__.return_value.connect_ex.return_value = 1
                demo.main()
                self.assertEqual(run.call_args.args[0][1:], ['infra/local/stack.py','start','--preserve-fixtures'])
                check.assert_called_once_with(self.spec)

    def test_stopped_extraction_does_not_claim_another_running_mock(self):
        with tempfile.TemporaryDirectory() as work, patch.object(demo, 'ROOT', Path(work)), \
             patch.object(demo, 'get') as get:
            with self.assertRaisesRegex(ValueError, 'this extraction'):
                demo.check(self.spec)
            get.assert_not_called()

    def test_listener_must_match_checked_out_folder_group_and_loopback(self):
        target = Path('/path with spaces/apps/web')
        for folder, listener, valid in [
                (target, 'p42\ng41\nf12\nn127.0.0.1:3091\n', True),
                (Path('/different/apps/web'), 'p42\ng41\nf12\nn127.0.0.1:3091\n', False),
                (target, 'p42\ng99\nf12\nn127.0.0.1:3091\n', False),
                (target, 'p42\ng41\nf12\nn*:3091\n', False),
                (target, 'p42\ng41\nf12\nn127.0.0.1:3091\np89\ng89\nf1\nn[::1]:3091\n', False),
                (target, '', False)]:
            with self.subTest(folder=folder, listener=listener), patch.object(
                    demo.subprocess, 'check_output', side_effect=[f'p41\nfcwd\nn{folder}\n', listener]):
                self.assertEqual(demo.owns_listener(41, target, 3091), valid)

    def test_missing_or_redirected_process_state_is_not_authority(self):
        with tempfile.TemporaryDirectory() as temp:
            state = Path(temp).resolve()
            pid = state/'web.pid'
            for value in ['', '0', '-1', '12?', 'seven', '99999999999999999999999999999']:
                pid.write_text(value)
                with self.subTest(value=value), self.assertRaises(ValueError):
                    demo.recorded_pid(pid)
            real = state/'real'
            real.write_text('123\n/path/to/database\n')
            self.assertEqual(demo.recorded_pid(real), 123)
            link = state/'redirect'
            link.symlink_to(real)
            with self.assertRaises(ValueError):
                demo.recorded_pid(link)


if __name__ == '__main__':
    unittest.main()
