# Independent releases

Each launcher card reads https://raw.githubusercontent.com/randomahhhh31-creator/Nightshift/main/release/ followed by racing.json, air.json or launcher.json. The JSON stores the product version, release tag, changelog path, each artifact name, exact HTTPS URL, length and SHA-256 digest. GitHub repository access and TLS are trusted. A hash from the same channel cannot protect against a compromised publisher. Android also checks the existing signing identity. Windows executables have no Authenticode signature.

## Maintainers

1. Prepare releases on an integration branch. Update only the affected project version and export presets or launcher assembly, display version and Android manifest. Increment that package's Android versionCode. Build cleanly, sign Android outside Git, verify package identity and compare signer to the previous release. Include the appropriate credits archives and SHA256SUMS.txt alongside downloads.
2. From the repository root run e.g. `./release/Prepare.ps1 -Component air -Version 1.8.1 -Directory build/candidate` on the final EXE and APK. Update air.md and review the diff. Future tags are air-v1.8.1, racing-v1.8.1 or launcher-v1.3.1, independently. Never overwrite released files.
Before pushing any feed run `./release/Check.ps1`, and after publishing run it with `-Download`.

3. Only after explicit owner approval publish the correct assets and verify final public downloads before switching the corresponding feed on main. Launcher 1.3.0 accepts only the tags racing-vX.Y.Z, air-vX.Y.Z, launcher-vX.Y.Z and v1.8.0 in a feed. It rejects any other combined tag, such as v1.9.0. Mark individual releases with make_latest=false. Launchers before 1.3 ignore the feeds and read GitHub Latest, so when both games share a version also publish a combined release tagged vX.Y.Z with all six binaries and mark it Latest. Both game versions must equal that tag for legacy Android checks. Use the same files in the combined and individual releases. The -Bridge switch was for v1.8.0 only. Old installations must download the new launcher once for later independent channels. Keep previous tags and builds.
4. Test a clean profile and an existing install on each platform. Update one product, check the others' hashes and profile data, launch, reconnect with matching peers and check rollback. Test interruptions, insufficient space and rejected signatures. Document evidence and limitations before promoting.

## One platform ready before the other

Launchers up to 1.3.0 read one feed per product and show an error on a platform whose file is missing from it. A file from an older release cannot fill the gap: the URL must use the feed's tag, and Android rejects an APK whose version differs from the feed's. So hold the feed until both files are ready.

Proposed for launcher 1.4.0, not built: each launcher first reads a feed for its own platform, such as air.android.json, and falls back to air.json. The platform feeds can then move separately. air.json changes only when both files are ready, so older launchers never see an incomplete feed.

## Recovery

Windows uses %LOCALAPPDATA%/Nightshift/Game, Air and Launcher/vX.Y.Z. The updater verifies a temporary file before replacement. Use the game's rollback button to swap with .previous. For a launcher update open the verified version folder, close the old launcher and run the new file. Reopen the older copy to revert. Keep Radio and user profiles in place.

Android uses separate package sandboxes for com.randomahhhh31creator.nightshift, com.randomahhhh31creator.nightshiftair.play and com.randomahhhh31creator.nightshift.launcher. The OS prompts before replacing a package. Cancel a pending install to retain the current version. Recover an already installed bad update by releasing the known-good code with a higher version and versionCode, signed with the original key. Do not uninstall or clear data. Recheck profile compatibility before recovery.

## Offline bridge test on Windows

From the repository root, set $candidate to the folder of final bridge binaries and $old to the previous combined release folder. Use a disposable environment. The fixture uses a temporary profile and synthetic HTTP responses with real files. It never executes downloaded content.

```powershell
Copy-Item "$candidate/NightshiftLauncher.exe" build/ -Force
& "$env:WINDIR/Microsoft.NET/Framework64/v4.0.30319/csc.exe" /nologo /target:exe /platform:x64 /reference:System.Net.Http.dll /reference:System.Web.Extensions.dll /out:build/UpdateTest.exe /reference:build/NightshiftLauncher.exe launcher/UpdateTest.cs
./build/UpdateTest.exe $candidate $old
```

