"""Local-only tests for isolated release packaging. No SDK or device required."""
import io
import plistlib
import sys
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'infra/local'))
from candidate_artifacts import inspect_package, verify_badging


def fixture(platform='android', target='standalone', extra=None, auto_links=False, kernel=b'', dex=b''):
    bundle = io.BytesIO()
    host = target == 'shop'
    with zipfile.ZipFile(bundle, 'w') as z:
        if platform == 'android':
            z.writestr('lib/arm64-v8a/libflutter.so', b'engine')
            if dex:
                z.writestr('classes3.dex', dex)
            assets = 'assets/flutter_assets/'
            address = b'http://10.0.2.2:4391'
        else:
            info = {
                'CFBundleIdentifier': 'com.djltravel.qa.' + target,
                'CFBundleDisplayName': 'Shop QA' if host else 'Travel QA',
                'CFBundleVersion': '123', 'CFBundleSupportedPlatforms': ['iPhoneSimulator'],
                'NSAppTransportSecurity': {'NSAllowsLocalNetworking': True},
            }
            if host:
                info['FlutterDeepLinkingEnabled'] = auto_links
                info['CFBundleURLTypes'] = [{'CFBundleURLName':info['CFBundleIdentifier'], 'CFBundleURLSchemes':['djltravelqa']}]
            z.writestr('Runner.app/Info.plist', plistlib.dumps(info))
            assets = 'Runner.app/Frameworks/App.framework/flutter_assets/'
            address = b'http://127.0.0.1:4391'
        z.writestr(assets + 'kernel_blob.bin', address + (b' djltravelqa' if host else b'') + kernel)
        z.writestr(assets + ('packages/djl_travel/' if host else '') + 'assets/fonts/Geist-Latin.ttf', b'font')
        for lang in ('fr', 'es', 'zh-Hans', 'zh-Hant'):
            z.writestr(assets + 'packages/djl_languages/messages/' + lang + '.json', b'{}')
        if extra:
            z.writestr(extra, b'x')
    bundle.seek(0)
    return bundle


class CandidateChecks(unittest.TestCase):
    def test_mock_products_exclude_card_sdk_and_registration(self):
        for target in ('standalone','shop'):
            for platform, extra in [
                ('ios', {'extra':'Runner.app/Frameworks/StripeCore.framework/StripeCore'}),
                ('ios', {'extra':'Runner.app/Frameworks/stripe_ios.framework/stripe_ios'}),
                ('android', {'dex':b'Lcom/stripe/android/core/AppInfo;'}),
                ('android', {'dex':b'Lcom/flutter/stripe/StripeAndroidPlugin;'}),
                ('android', {'kernel':b'package:flutter_stripe/flutter_stripe.dart'}),
            ]:
                with self.subTest(platform=platform, target=target, part=extra), self.assertRaises(ValueError):
                    inspect_package(fixture(platform, target, **extra), platform, target, 123, 4391)

    def test_shop_has_only_one_ios_delivery_path(self):
        with self.assertRaises(ValueError):
            inspect_package(fixture('ios', 'shop', auto_links=True), 'ios', 'shop', 123, 4391)

    def test_both_products_and_platforms(self):
        for platform in ('android', 'ios'):
            for target in ('shop', 'standalone'):
                with self.subTest(platform=platform, target=target):
                    inspect_package(fixture(platform, target), platform, target, 123, 4391)

    def test_mislabelled_install(self):
        for wrong in ('lib/x86_64/libdartjni.so', 'assets/traveler.key', 'assets/ds-amex.pem', '../out', '._metadata'):
            with self.subTest(entry=wrong), self.assertRaises(ValueError):
                inspect_package(fixture(extra=wrong), 'android', 'standalone', 123, 4391)

    def test_port_version_and_scheme_are_bound(self):
        for args in [('standalone', 123, 4392), ('standalone', 123, 439), ('standalone', 99, 4391), ('shop', 123, 4391)]:
            with self.subTest(args=args), self.assertRaises(ValueError):
                inspect_package(fixture('ios'), 'ios', *args)

    def test_android_badging(self):
        good = ("package: name='com.djltravel.qa.shop' versionCode='123' versionName='0.1.0'\n"
                "application-label:'Shop QA'\napplication-debuggable\nnative-code: 'arm64-v8a'\n")
        verify_badging(good, 'shop', 123)
        for bad in [good.replace('123','122'), good.replace('Shop QA','Travel QA'),
                    good.replace('application-debuggable',''), good.replace('qa.shop','shop')]:
            with self.assertRaises(ValueError):
                verify_badging(bad, 'shop', 123)


if __name__ == '__main__':
    unittest.main()
