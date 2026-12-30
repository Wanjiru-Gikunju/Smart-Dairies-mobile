# Smart Dairies Mobile

The Flutter app Margaret uses every day: milk from farmers, where it went, the
branches' leftovers and money, mala, money out, farmer rates, slips and the
monthly profit. It works offline and syncs with the
[Smart Dairies backend](../smart-dairies-backend). It follows the Lishe Poa
app layout (Riverpod, go_router, dio, Hive, secure storage).

## Screens

| Tab | What Margaret does there |
| --- | --- |
| **Today** | The milk-can gauge ("X of Y L accounted for") and the day path: morning milk, morning delivery, evening milk, evening delivery, end of day at branches, money out. The next step is the big green card. |
| **Farmers** | Each farmer's rate and litres this month. Rates for the month are confirmed once, on the 1st; a mid-month change starts on a chosen day. Advances, adding a farmer, marking that a farmer stopped bringing milk. |
| **Money** | Money out (fuel, electricity, water, cows, worker, rent, other, and family money kept apart from profit), fixed monthly costs, prepaid customers. |
| **Month** | Profit, money in and out per branch and cost, Gikunju's milk and its value, gaps, and the farmers to pay. Each farmer's slip is shared as a PDF (WhatsApp) and marked as paid. |

## Run it

The backend must be running first (see its README).

```bash
flutter pub get
flutter run                        # Android emulator: talks to http://10.0.2.2:8000
```

For Margaret's phone, build with the real server address (HTTPS):

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-SERVER/api/v1
# Install: build/app/outputs/flutter-apk/app-release.apk
```

Plain HTTP is only allowed to `10.0.2.2` and `localhost`
(`android/app/src/main/res/xml/network_security_config.xml`).

## How saving works

Every entry is saved on the phone first (Hive `records`) and put in the
`outbox`. The app syncs two seconds after a change, every minute while
open, and when it is reopened. If the phone is offline, entries wait in the
outbox; the calculated screens (Today checks, slips, report) show their last
copy with a "last updated" note.

## Layout

| Folder | What is there |
| --- | --- |
| `lib/core` | Colours, theme, settings, number and date formatting |
| `lib/shared/services` | API client, local store, sync (`dairy_repository.dart`), slip PDF |
| `lib/shared/providers` | Riverpod providers |
| `lib/shared/routing` | Routes and the four bottom tabs |
| `lib/shared/widgets` | Cards, number boxes, notices, gauge, save bar |
| `lib/features` | One folder per area: auth, today, collection, deliveries, branches, money, farmers, month |

## Checks

```bash
flutter analyze
flutter test
```

`pubspec.yaml` pins `image` to 4.8.0: newer versions (pulled in by `pdf`)
do not compile with the `archive` version this Flutter SDK resolves.
