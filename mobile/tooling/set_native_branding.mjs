import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

function replaceExactlyOne(relativePath, pattern, replacement) {
  const path = resolve(relativePath);
  const contents = readFileSync(path, 'utf8');
  const matches = [...contents.matchAll(new RegExp(pattern.source, pattern.flags))];
  if (matches.length !== 1) {
    throw new Error(`Expected one native branding field in ${relativePath}; found ${matches.length}.`);
  }
  writeFileSync(path, contents.replace(pattern, replacement), 'utf8');
}

const platform = process.argv[2];
if (platform === 'android') {
  replaceExactlyOne(
    'mobile/android/app/src/main/AndroidManifest.xml',
    /android:label="[^"]*"/g,
    'android:label="RASEED"',
  );
} else if (platform === 'windows') {
  replaceExactlyOne(
    'mobile/windows/runner/main.cpp',
    /window\.Create\(L"[^"]+"/g,
    'window.Create(L"RASEED"',
  );
  replaceExactlyOne(
    'mobile/windows/runner/Runner.rc',
    /VALUE "FileDescription", "[^"]*"/g,
    'VALUE "FileDescription", "RASEED"',
  );
  replaceExactlyOne(
    'mobile/windows/runner/Runner.rc',
    /VALUE "ProductName", "[^"]*"/g,
    'VALUE "ProductName", "RASEED"',
  );
  replaceExactlyOne(
    'mobile/windows/runner/Runner.rc',
    /VALUE "InternalName", "[^"]*"/g,
    'VALUE "InternalName", "raseed"',
  );
  replaceExactlyOne(
    'mobile/windows/runner/Runner.rc',
    /VALUE "OriginalFilename", "[^"]*"/g,
    'VALUE "OriginalFilename", "raseed.exe"',
  );
  replaceExactlyOne(
    'mobile/windows/CMakeLists.txt',
    /set\(BINARY_NAME\s+"[^"]+"\)/g,
    'set(BINARY_NAME "raseed")',
  );
} else {
  throw new Error('Usage: node mobile/tooling/set_native_branding.mjs <android|windows>');
}
