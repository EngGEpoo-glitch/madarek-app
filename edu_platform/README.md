# edu_platform

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Firebase: rules, indexes and storage

This folder is the only place the Firebase config lives. `firebase.json` here
points at `firestore.rules`, `firestore.indexes.json` and `storage.rules`, and
`.firebaserc` selects the `madarek-app-abc43` project, so a deploy from anywhere
else cannot apply a different set of rules.

Deploy the rules, indexes and storage rules from this folder:

```
cd edu_platform
firebase deploy --only firestore:rules,firestore:indexes,storage
```

Notes:

- There is no second copy of the rules at the repository root any more. Do not
  add one: two files that both claim to be "the" rules is how the app ended up
  running a rules file that no longer matched the code.
- Storage uploads (PDF handouts) need the Blaze plan, so on the free plan the
  upload path fails. Teachers can paste a Google Drive link instead.
- The admin account is created by hand in the Firebase console. No app or
  client code can create an `admin` role.
