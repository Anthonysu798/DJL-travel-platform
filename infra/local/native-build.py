"""Build the Flutter app from a clean source copy for a named iOS simulator and Android.

Runs the mobile quality gate (apps/mobile/tool/check.sh: analyze, every test, lib/ coverage threshold) on the
copy, then a debug APK and an arm64 iOS Simulator build. The JSON report goes to
artifacts/local/native-clean-build.json; pass --publish to write docs/qa/native-clean-build.json as reviewed
evidence instead.
"""
import argparse,datetime,hashlib,json,os,shutil,subprocess,tempfile
from pathlib import Path
root=Path(__file__).resolve().parents[2]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--simulator',required=True,help='Installed iOS simulator UDID from xcrun simctl list devices')
parser.add_argument('--offline',action='store_true',help='Use already downloaded Dart packages')
parser.add_argument('--publish',action='store_true',help='Write the report to docs/qa/native-clean-build.json (reviewed evidence)')
a=parser.parse_args()
flutter=os.environ.get('DJL_FLUTTER') or shutil.which('flutter')
if not flutter:parser.error('Flutter SDK is required')
ignore=shutil.ignore_patterns('build','.dart_tool','Pods','ephemeral','.symlinks','.gradle','.kotlin','.idea','xcuserdata','*.iml','.DS_Store','local.properties','Generated.xcconfig','flutter_export_environment.sh','.flutter-plugins-dependencies','GeneratedPluginRegistrant.java','GeneratedPluginRegistrant.m','GeneratedPluginRegistrant.h','key.properties','*.keystore','*.jks','coverage','failures')
report={'startedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='seconds'),'source':json.loads(subprocess.check_output(['python3','infra/local/build-id.py','--json'],cwd=root)),'simulator':a.simulator,'fixture':'Fresh mobile and Dart contract source copy; host toolchain and downloaded dependency caches reused.','platforms':{}}
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
# tool/check.sh calls `flutter` from PATH, so the selected SDK goes first.
env={**os.environ,'CI':'true','COCOAPODS_DISABLE_STATS':'true','FLUTTER_SUPPRESS_ANALYTICS':'true',
  'PATH':str(Path(flutter).resolve().parent)+os.pathsep+os.environ.get('PATH','')}
with tempfile.TemporaryDirectory(prefix='djl-native-build-') as temp:
  dest=Path(temp);app=dest/'apps/mobile'
  shutil.copytree(root/'apps/mobile',app,ignore=ignore)
  shutil.copytree(root/'packages/contracts/generated/dart',dest/'packages/contracts/generated/dart',ignore=ignore)
  shutil.copytree(root/'packages/i18n',dest/'packages/i18n',ignore=ignore)
  def run(cmd,cwd=app):subprocess.run(cmd,cwd=cwd,env=env,check=True)
  cmd=[flutter,'--suppress-analytics','--no-version-check']
  run(cmd+['pub','get']+(['--offline'] if a.offline else []))
  run(['sh','tool/check.sh'])
  report['qualityGate']={'status':'pass','command':'apps/mobile/tool/check.sh'}
  run(cmd+['build','apk','--debug','--no-pub'])
  apk=app/'build/app/outputs/flutter-apk/app-debug.apk'
  report['platforms']['android']={'status':'pass','apkSha256':digest(apk),'bytes':apk.stat().st_size}
  run(['pod','install'],app/'ios')
  derived=dest/'ios-build'
  run(['xcodebuild','-quiet','-workspace',str(app/'ios/Runner.xcworkspace'),'-scheme','Runner','-configuration','Debug','-destination','platform=iOS Simulator,id='+a.simulator,'-derivedDataPath',str(derived),'ARCHS=arm64','ONLY_ACTIVE_ARCH=YES','build'])
  binary=derived/'Build/Products/Debug-iphonesimulator/Runner.app/Runner'
  report['platforms']['ios']={'status':'pass','binarySha256':digest(binary),'bytes':binary.stat().st_size}
report['completedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='seconds')
target=root/('docs/qa' if a.publish else 'artifacts/local')/'native-clean-build.json'
target.parent.mkdir(parents=True,exist_ok=True)
target.write_text(json.dumps(report,indent=2)+'\n')
print('PASS clean Flutter quality gate (analyze, tests, coverage), debug Android APK and arm64 iOS Simulator application. Report: '+str(target.relative_to(root)))
