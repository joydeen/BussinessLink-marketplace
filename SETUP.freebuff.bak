# BusinessLink setup

## 1. Get the project ready

1. Create a new Supabase project, or open your existing one, on supabase.com.
2. Wait until the project is ready.
3. Copy the **Project URL** and **publishable key** from **Project Settings → API**.

## 2. Connect the app

In `index.html`, paste your Project URL and publishable key near the top of the script:

```
const SB_URL = 'https://YOUR_PROJECT.supabase.co';
const SB_KEY  = 'sb_publishable_YOUR_KEY';
```

Only the publishable key goes here. Never put the secret key, `service_role` key, or `GEMINI_API_KEY` in `index.html` or any public file.

## 3. Create the database

1. Open **SQL Editor** in Supabase.
2. Paste all of `schema.sql`.
3. Press **Run**.

Run it again after any future change to `schema.sql`.

## 4. Configure auth

1. Go to **Authentication → URL configuration**.
2. Set **Site URL** to your deployed app address.
3. Add your live URL and your local address to **Redirect URLs**.
4. Turn on the sign-in methods you use (email, phone, Google).

## 5. Connect your own account

1. Sign in with your email and password (or phone).
2. Run your own business profile.
3. Make yourself an admin:

```sql
UPDATE public.profiles SET role = 'admin'
WHERE id = (SELECT id FROM auth.users WHERE email = 'you@your-email.com');
```

## 6. Image storage

`schema.sql` already creates the `images` bucket and upload rules. Uploads go to `YOUR_PROJECT.supabase.co/storage/v1/object/public/images/...`.

## 7. Deploy the helper chat function (optional)

The helper widget calls a Supabase Edge Function called `chat`. To turn it on:

1. Get an OpenRouter API key.
2. Install and sign in to Supabase CLI (one time):

```bash
npx supabase login
```

3. Link this folder to your Supabase project (use your project ref from the dashboard URL):

```bash
npx supabase link --project-ref YOUR_PROJECT_REF
```

4. Save the OpenRouter key as a Supabase secret:

```bash
npx supabase secrets set OPENROUTER_API_KEY=your_key
```

5. Deploy the function:

```bash
npx supabase functions deploy chat --no-verify-jwt
```

Notes:
- Keep the OpenRouter key in Supabase secrets only. Do not put it in `index.html`, `SETUP.md`, or Git.
- If you use the Supabase dashboard editor, paste `supabase/functions/chat/index.ts` and set the same secret in the dashboard.
- After deploy, test the chat button in the app. If it says the helper is not switched on yet, the secret or deploy is missing.

## 8. Check it works

1. Open the app in a browser.
2. Go to Marketplace or Help & contact.
3. Press the chat button and ask a question.
4. If the answer is missing, check the function secret and deploy.

## 9. Keep rules in mind

- Never put a secret key in `index.html`.
- Never put `service_role` in the browser.
- Top bar currency label must always show USD.
- Contact numbers show only on the Help & contact page.
- Run `schema.sql` again after any database change.
