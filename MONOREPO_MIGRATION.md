# Relocating Travel

Start with an independent product under products/travel. Preserve the internal directories, lockfiles, scripts, database migrations, tests, documentation and PRD. Exclude local artifacts, provider secrets, build output, Pods, dependencies, signing files and local environment files. Do not merge unrelated lockfiles or install hooks. Register product jobs in the host CI explicitly. Nested .github/workflows files will not run automatically.

The CLI resolves its root from its own location. Use Node from .nvmrc, npm, Python 3, Flutter with Dart 3.10.4 or compatible, PostgreSQL 16+ client and server tools, and ImageMagick 7. Run these commands from the product folder.

```sh
tooling/djl-travel doctor
tooling/djl-travel install
tooling/djl-travel check
tooling/djl-travel preview
tooling/preview-platform start
tooling/preview-platform status
```

The preview wrapper reserves loopback ports 4318, 3018, 3019 and 55448 for API, traveler web, staff and PostgreSQL. It uses an isolated state folder. The default clean start uses synthetic inventory. With existing private test configuration, start instead with `tooling/preview-platform start --sandbox`. The same flag must accompany sandbox database operations. Never copy provider secrets into the host tree or a client build. On an already running preview use status before restarting any service.

```sh
cd apps/mobile
flutter run --dart-define=DJL_PLATFORM_ENABLED=true --dart-define=DJL_PROVIDER_SANDBOX=true --dart-define=DJL_API_URL=http://127.0.0.1:4318
```

For synthetic mode omit the provider flag. Android emulators use 10.0.2.2 in place of 127.0.0.1. For a separate web build set NEXT_PUBLIC_DJL_PLATFORM=1 at build time and configure API_ORIGIN at runtime. Set DJL_PLATFORM_ENABLED=1 on both API and worker. The preview wrapper handles those switches.

## Publishing and verification

Edit packages/travel-data/catalog.json and add authorized sources to its photos directory. Keep slugs stable. The CLI validates sources and metadata. Publishing produces WebP sizes up to 320, 640, 960 and 1440 pixels without upscaling. Configure DJL_MEDIA_ROOT for persistent local storage. Optional S3 mode requires the AWS CLI, DJL_MEDIA_BUCKET, a matching HTTPS DJL_MEDIA_ORIGIN on the API and web gateway, and optionally DJL_S3_ENDPOINT. Verify access and object availability separately.

```sh
tooling/preview-platform preview
tooling/preview-platform publish --sandbox
tooling/preview-platform history --sandbox
npm --prefix services/api run test:platform
tooling/djl-travel test
tooling/djl-travel build
python3 tooling/verify-portability.py
```

The relocation probe builds both Flutter bundles under a disposable nested path containing spaces, checks the contract, imports the API, validates the catalog and runs sample host tests. Warm npm and Flutter caches first. Use the --web option to include offline npm installation, type checking and production builds for web and staff. Copy .github/workflows/travel-portability.yml to the host workflow directory and call it with the product_root input. Its hosted run is unverified. The real host must supply its CI runner, customer exchange, payment adapter and release identifiers.
