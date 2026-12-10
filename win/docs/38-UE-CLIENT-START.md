# UE client start

The PixDog client is moving to Unreal. The Rust server under `win/server` stays the shared-state host and the development protocol is unchanged.

The Unreal project is `C:\Users\ziye\Documents\Unreal Projects\pixDemo`. Read `Docs/MIGRATION.md` there before continuing the client. The first slice is a C++ development link: it joins `127.0.0.1:17660`, sends `selectSpawn`, then reports `clientPose` from the local character. It does not add server work.

The Godot client under `win/client` is still present. Do not delete it until the Unreal client covers the same play.
