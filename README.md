<img src="design/icon/preview-192.png" width="88" alt="SpendSense icon">

# SpendSense

**[Try the demo in your browser](https://mohammed-ifzal.github.io/spendsense/)** (tap "Try the demo", no account needed)
or [download the Android app](https://github.com/mohammed-ifzal/spendsense/releases/latest).

As a student I pay for almost everything by UPI: canteen lunches, autos, and whole dinner bills that friends pay me back
for later. My bank app shows ₹500 for a dinner where my share was ₹100, so it can't tell me what I spent or what is safe to
spend for the rest of the month. SpendSense keeps both numbers. The balance matches the bank, and spending counts only my share.

| Home | Add | Check and save | Insights |
|---|---|---|---|
| <img src="docs/screenshots/home.png" width="200" alt="Home: safe to spend today and account balances"> | <img src="docs/screenshots/quick-entry.png" width="200" alt="Quick entry: a payment typed in plain words"> | <img src="docs/screenshots/confirm-one.png" width="200" alt="Editable confirmation of a split bill"> | <img src="docs/screenshots/insights.png" width="200" alt="Insights: spending by category"> |

| Plan | People | Ask |
|---|---|---|
| <img src="docs/screenshots/plan.png" width="200" alt="Plan: bills and budgets"> | <img src="docs/screenshots/people.png" width="200" alt="People: who owes whom"> | <img src="docs/screenshots/advisor.png" width="200" alt="Ask: a question answered from the user's own entries"> |

All names and amounts in the screenshots and the demo are made up. The answer in the Ask picture is a sample.

## What it does

- **Type a payment the way you'd say it.** "Metro card 200, chai 20, moved 2000 from savings to spending" becomes separate
  entries to check. Nothing is saved until you press Save. There is a normal form too.
- **Shared bills.** Split what you paid, note what you owe, record full or partial repayments, see the net per person.
- **Safe to spend today.** The spending account's balance minus the bills due this month, divided by the days left.
- **Insights, budgets and recurring bills.** Spending by category for any period, and no-spend days.
- **Ask.** A chat that answers from your own entries and can't change them.
- **Your data.** CSV export, a privacy note, and an option that deletes the account and everything in it.

Only on Android: the Quick Settings tile, the home-screen widget, reminders, and app lock with fingerprint or PIN.

## How it fits together

```mermaid
flowchart LR
    subgraph client[Flutter app]
        entry[Quick entry: tile, widget or button] --> app[App]
        demo[Demo: data in memory] -.-> app
    end
    subgraph supabase[Supabase]
        auth[Auth]
        db[(Postgres with row level security)]
        proxy[claude-proxy Edge Function]
        del[delete-account Edge Function]
    end
    app -- sign in --> auth
    app -- "queries and save functions, as the signed-in user" --> db
    app -- "text to parse, chat messages" --> proxy
    app -- "typed DELETE" --> del
    proxy -- "checks the user and the daily limit, adds the API key" --> claude[Claude API]
```

The chat's tools run inside the app. Claude asks for data, the app runs a read query as the signed-in user, and sends the
result back through the proxy.

## Decisions worth explaining

- **The ledger matches the bank.** `transactions.amount` is always the money that really moved. If I pay ₹500 for five
  people, the entry is ₹500 and `own_share` is ₹100. Balances use `amount`; spending and budgets use `own_share`. If someone
  else paid, no transaction exists until I pay them back.
- **Money is calculated in integer paise.** Dart does the arithmetic on integers and Postgres stores `numeric(12,2)`, so
  floating-point errors can't build up. When a split doesn't divide evenly, the leftover paise go to the payer.
- **Model output has a contract.** The parser must return JSON that fits a fixed schema. The app checks it again: a missing
  amount stays blank instead of being guessed, and a low-confidence result opens the form with the original text kept.
- **The chat can only read.** It has six tools, all of them read queries, run with the user's own session. Row level
  security decides what they can see.
- **Saves are all or nothing.** `save_transaction` writes a payment and everyone's shares in one database transaction.
  Postgres rejects a split that doesn't add up, even if the app has a bug. The app creates the entry's ID, so retrying a save
  doesn't add it twice.
- **AI costs have a ceiling.** The proxy allows each user 40 sentences and 20 questions a day. The count is one atomic
  statement in Postgres that only the server can run. When the limit is reached the form still works.
- **The API key never reaches the client.** It is a Supabase secret. The proxy also limits models, fields, request size and
  output length.
- **The demo is the real app.** It swaps the database client for a small in-memory one, so every screen and calculation is
  the same code, and nothing goes over the network.

## Tech

Flutter and Dart, with small Kotlin parts for the tile and widget. Supabase: Postgres, Auth and Edge Functions (Deno,
TypeScript). Claude API: Haiku 4.5 for parsing and month summaries, Sonnet 5.6 for the chat.

Android permissions: internet, biometric (app lock) and notifications (reminders).

## Run it yourself

You need Flutter, the Android SDK, the [Supabase CLI](https://supabase.com/docs/guides/cli), a Supabase project and an
Anthropic API key.

1. In the Supabase SQL editor, run `supabase/schema.sql`, then the files in `supabase/migrations/` in number order.
2. Copy `.env.example` to `.env` and fill in the project URL and anon key. The anon key is public by design; row level
   security protects the data.
3. Deploy the functions:

   ```
   supabase link --project-ref <your-project-ref>
   supabase secrets set ANTHROPIC_API_KEY=<your-key>
   supabase functions deploy claude-proxy delete-account
   ```

   For your own web address, change `WEB_ORIGINS` in `supabase/functions/_shared/http.ts` first.
4. In Supabase, open Authentication and add a user. The sign-up link is off (`AuthScreen.signUpsOpen`).
5. Run `flutter pub get`, then `flutter run`.

Tests: `flutter test`, `flutter test tool/flows.dart` (the main flows tapped through the real screens) and
`deno test --allow-env supabase/functions/functions_test.ts`.

**Release build.** Put your keystore in `android/` and create `android/key.properties` with `storeFile`, `storePassword`,
`keyAlias` and `keyPassword`, then run `flutter build apk --release`. Both files are gitignored.

Fonts: Geist and Source Serif 4, both under the SIL Open Font License (`assets/fonts/`).
