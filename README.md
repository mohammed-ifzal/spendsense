<img src="design/icon/preview-192.png" width="88" alt="SpendSense icon">

# SpendSense

**[Open the live demo](https://mohammed-ifzal.github.io/spendsense/)**, or [get the Android app](https://github.com/mohammed-ifzal/spendsense/releases/latest)

I'm a student and I pay for almost everything by UPI. When I pay ₹500 for a dinner with four friends, my bank says I spent
₹500, but my share was ₹100. SpendSense keeps both numbers right: the balance matches the bank, and spending counts only
my share. It then tells me how much is safe to spend today.

<p>
<img src="docs/screenshots/home.png" width="190" alt="Home: safe to spend today and account balances">
<img src="docs/screenshots/confirm-one.png" width="190" alt="Splitting a bill between five people">
<img src="docs/screenshots/insights.png" width="190" alt="Insights: spending by category">
<img src="docs/screenshots/people.png" width="190" alt="People: who owes whom">
</p>

## Try it

- **In the browser:** the [demo](https://mohammed-ifzal.github.io/spendsense/) opens straight away. No account, and the data is made up.
- **On Android:** download the APK from the [latest release](https://github.com/mohammed-ifzal/spendsense/releases/latest), allow the
  install when Android asks, then tap **Try the demo**.

New accounts are closed for now, and the AI features only work for my own login. They are off in the demo.

## What you can do

- **Log a payment** with a short form, or by typing a sentence like "metro 200, chai 20".
- **Split a bill** and see who owes you.
- **See what is safe to spend today**, after this month's bills.
- **Set budgets and bills**, and see where the money went.
- **Ask questions** about your own spending in a chat that can read your entries but never change them.
- **Pick a home-screen widget** on Android. There are seven, and amounts can be hidden.

<img src="docs/screenshots/widgets.png" width="640" alt="The home-screen widgets in three styles and two sizes, plus a one-row bar">

## How it's built

A Flutter app talks to Supabase (Postgres, login and two small server functions). AI requests go through one of those
functions to the Claude API, so the API key never reaches the app.

```mermaid
flowchart LR
    app[Flutter app] --> db[(Supabase Postgres)]
    app --> fn[Server function] --> claude[Claude API]
```

Choices I'd explain in an interview:

- **Money is stored as it moved.** A ₹500 dinner is a ₹500 entry with a ₹100 share. Balances use the first, spending uses the second.
- **No decimals in the maths.** Amounts are added up in whole paise, so rounding errors can't build up.
- **The database protects itself.** Each user can only read their own rows, and a split that doesn't add up is refused.
- **AI output is only a draft.** It has to fit a fixed format, and nothing is saved until you check it.
- **AI has limits.** Only logins on a list can use it, with a daily maximum, both checked on the server.
- **The demo is the real app.** Only the database is swapped, for one that lives in memory.

<details>
<summary><b>Run your own copy</b></summary>

You need Flutter, the Android SDK, the [Supabase CLI](https://supabase.com/docs/guides/cli), a Supabase project and, for the AI
features, an Anthropic API key.

1. In the Supabase SQL editor, run `supabase/schema.sql`, then the files in `supabase/migrations/` in number order.
2. Copy `.env.example` to `.env` and fill in your project URL and anon key.
3. In Supabase, open Authentication and add a user. Copy its user ID.
4. Deploy the functions:

   ```
   supabase link --project-ref <your-project-ref>
   supabase secrets set ANTHROPIC_API_KEY=<your-key> ALLOWED_USER_IDS=<user-id>
   supabase functions deploy claude-proxy delete-account
   ```

   For your own web address, change `WEB_ORIGINS` in `supabase/functions/_shared/http.ts` first.
5. Run `flutter pub get`, then `flutter run`.

Tests: `flutter test`, `flutter test tool/flows.dart` and `deno test --allow-env supabase/functions/functions_test.ts`

For a release build, put your keystore in `android/`, create `android/key.properties` with `storeFile`, `storePassword`, `keyAlias`
and `keyPassword`, then run `flutter build apk --release`.

</details>

Fonts: Geist and Source Serif 4, both under the SIL Open Font License.
