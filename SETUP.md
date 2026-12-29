# BusinessLink Marketplace — setup guide

This file shows how to set up the app again from zero: Supabase (database, rules, storage, accounts), Google Cloud Console (sign in with Google), the app settings and hosting.

Project values used today:

| Item | Value |
| --- | --- |
| Supabase project ID | `tdooarlsdyeeqghhduzt` |
| Supabase address | `https://tdooarlsdyeeqghhduzt.supabase.co` |
| Publishable key | in `index.html`, in `SB_KEY` |
| App files | `index.html`, `schema.sql`, `_redirects`, `robots.txt`, `og-image.png` |
| Storage bucket | `images` |
| Admin role | `profiles.role = 'admin'` |

The app has no fixed live address in the files. Store links use the host that serves `index.html` (`https://<your-domain>/store/<slug>`).

---

## Part 1 — Supabase

### 1.1 Create or open the project

1. Go to https://supabase.com/dashboard and log in.
2. Open the project `tdooarlsdyeeqghhduzt`, or click **New project** for a new one.
3. Wait until it is ready.

### 1.2 Run the schema

1. Open **SQL Editor → New query**.
2. Paste the whole of `schema.sql` and press **Run**.
3. It is safe to run again. On an older project it adds the business profile columns, the `products.unit` column, the `business_directory` view and rebuilds the policies.

The schema makes:
- Tables: `profiles`, `stores`, `products`, `orders`, `order_items`, `threads`, `messages`, `wishlist`, `saved_sellers`.
- View `business_directory`: public business details for the Businesses page. It needs `profile_done = true` and a business type.
- Row Level Security on all nine tables, with the policies listed in `README.md`.
- Functions and triggers: `is_admin`, `owns_store`, `in_thread`, `handle_new_user` (trigger on new accounts), `guard_profile`, `guard_store`, `guard_product`, `place_order`, `set_order_status`, `product_sales`.
- The public storage bucket `images` with 5 MB limit, JPEG/PNG/WebP only, and upload/delete rules for a user's own folder.

### 1.3 Copy the keys

1. Open **Project Settings → API** (or **API Keys**).
2. Copy the **Project URL** and the **publishable (anon) key**.
3. Put them at the top of the script in `index.html`:

```js
const SB_URL = 'https://<project-id>.supabase.co', SB_KEY = '<publishable key>';
```

4. Save. If either value is empty, the app shows "Connect your backend".

Only the publishable key goes in the app. Never put the `service_role` key in `index.html`.

### 1.4 Email provider

1. Open **Authentication → Providers → Email**.
2. Make sure Email is on.
3. For a pilot, switch **Confirm email** off so people can sign up and shop at once.
4. For launch, keep **Confirm email** on and set the site address in **Authentication → URL Configuration**.

### 1.5 URL settings

1. Open **Authentication → URL Configuration**.
2. **Site URL**: your live site address, for example `https://<your-domain>/`.
3. **Redirect URLs**: add every address where the app runs:
   - `https://<your-domain>/`
   - The local test address, for example `http://127.0.0.1:5190/`
4. Press **Save**.

If the address is missing, Google sign-in returns to the wrong place or shows `redirect_uri_mismatch`.

### 1.6 Turn on the Google provider

Do this after Part 2.

1. Open **Authentication → Providers → Google**.
2. Turn the provider **on**.
3. Paste the **Client ID** and **Client Secret** from Google Cloud Console.
4. Copy the **Callback URL** that Supabase shows: `https://tdooarlsdyeeqghhduzt.supabase.co/auth/v1/callback`. Add this exact address to Google in Part 2.
5. Press **Save**.

### 1.7 Make yourself an admin

1. Open the app and create your own account (email + password, or Google).
2. Open **SQL Editor** and run, with your email:

```sql
update public.profiles set role = 'admin'
where id = (select id from auth.users where email = 'you@example.com');
```

3. Reload the app. An **Admin** button now shows in the header.

---

## Part 2 — Google Cloud Console

Google gives the sign-in screen its "Sign in with Google" button. Supabase is the middle man: Google sends the user to Supabase, and Supabase sends the user back to the app.

### 2.1 Create or open a project

1. Go to https://console.cloud.google.com and log in with the admin Google account.
2. Pick the project at the top, or click **New Project**, name it (for example "BusinessLink Sign-in") and click **Create**.

### 2.2 Set up the OAuth consent screen

1. Open **APIs & Services → OAuth consent screen**.
2. User type: **External**.
3. Fill in:
   - **App name**: what the user sees on Google's page, for example "BusinessLink Marketplace".
   - **User support email** and **Developer contact email**: your admin email.
4. Scopes: add `email`, `profile` and `openid`.
5. If the app is in **Testing** mode, open **Audience** and add your Gmail address under **Test users**. Only listed test users can sign in until you press **Publish app**.

### 2.3 Create the OAuth client

1. Open **APIs & Services → Credentials**.
2. Click **Create credentials → OAuth client ID**.
3. Application type: **Web application**.
4. Name: for example "BusinessLink web".
5. **Authorized JavaScript origins** (no path, no slash at the end):
   - `https://<your-domain>`
   - `http://127.0.0.1:5190`
6. **Authorized redirect URIs** (the Supabase callback, not the app page):
   - `https://tdooarlsdyeeqghhduzt.supabase.co/auth/v1/callback`
7. Click **Create**.
8. Copy the **Client ID** and **Client Secret**.
9. Go back to Part 1.6 and paste them into Supabase. Keep the secret out of every file.

If you change the domain or the Supabase project, add the new addresses here too.

---

## Part 3 — How the sign-in code works

This is already built in `index.html`.

### 3.1 Email and password

- Sign in posts to `/auth/v1/token?grant_type=password` with the email and password.
- Create account posts to `/auth/v1/signup` with the email, password, name (organisation) and `business_type`.
- On success the session (`access_token`, `refresh_token`, expiry, user id) is saved in `localStorage` under `bl_sess`.
- `refresh()` gets a new token with the refresh token when the old one is near its end. Every REST call goes through `api()`, which adds the `apikey` and, when signed in, `Authorization: Bearer <access_token>`.

### 3.2 Sign in with Google

1. The **Sign in with Google** button (class `gbtn`) calls `case 'google'`.
2. If the user is on create-account step 1, an organisation or store name must be typed first.
3. The app saves pending details in `sessionStorage` under `bl_oauth`: organisation, business type, and the page to return to (`after`, `afterId`).
4. The app goes to this address as a normal page change:

```
https://tdooarlsdyeeqghhduzt.supabase.co/auth/v1/authorize?provider=google&redirect_to=<encoded app address>
```

Use `location.href`. Do not use `fetch` here: a `fetch` call gives a CORS error on Supabase's redirect to Google.

5. Supabase sends the browser to Google. The user picks a Gmail account.
6. Google sends the browser back to the **Supabase callback URL**. Supabase checks the reply and sends the browser back to the app with `#access_token=...&refresh_token=...` at the end of the address.
7. On load, `takeHash()` reads the tokens, takes the user id from the token, saves the session, and removes the hash from the address. If `error_description` is in the hash, the app shows the message and stays signed out.
8. `boot()` reads `bl_oauth`, clears it, fills the profile name and business type if they are empty, and then calls `afterAuth()`. `afterAuth()` opens the business profile step if it is not done yet, or returns to the saved page.

### 3.3 Business profile step

After the first sign in, the app shows **Set up your business profile** until it is saved. The user first picks the account type: **Supplier**, **Wholesaler** or **Retailer**. Then the form asks for business or store name, main category, town or city, phone, registration number and description. Saving sets `profile_done = true` on the user's `profiles` row.

When the user has no business profile yet, the **Open your business profile** form opens next, prefilled with the profile details. Products, prices, estimated quantities and unit are added in Seller Centre → Products.

### 3.3a Businesses page and chat
- The **Businesses** page reads the `business_directory` view. It shows tabs for All, Suppliers, Wholesalers and Retailers, plus search and location filter. Guests can open it.
- **View profile** opens the store page `/store/<slug>`. **Message** opens a chat with that seller. A guest must sign in first; the app then opens the chat.
- A seller sees chats in Seller Centre → Messages. A buyer sees them in **Messages**.
- While a chat is open, the app loads new messages every 5 seconds. Elsewhere it reloads every 30 seconds.

### 3.4 Orders and stock

- Checkout calls the database function `place_order` with the cart lines (`product_id`, `qty`), name, phone, address and method. The function re-checks stock, prices, wholesale minimums, sale prices, delivery and collection switches, and store status. It splits the cart by store, makes one order per store, and reduces stock. Buyers cannot set prices.
- Sellers change an order status with `set_order_status`. Status 6 (Cancelled) puts stock back.
- `PAYMENT HOOK` in the checkout submit code marks where an online payment (EcoCash through Paynow, for example) would start. It needs a server-side function, because the gateway's secret key cannot be in the browser.

---

## Part 4 — Host the site

1. Upload the folder to Netlify, Cloudflare Pages or any static host. The files are flat: `index.html`, `schema.sql`, `_redirects`, `robots.txt`, `og-image.png`.
2. `_redirects` contains `/store/*  /index.html  200`. This makes store links like `/store/agro-feeds` open the app, which then loads the store by slug. On Vercel, add a rewrite from `/store/(.*)` to `/index.html`.
3. Do not upload `README.md` or `SETUP.md` if you do not want them public. They hold no secrets.
4. Add the live address to Supabase **Redirect URLs** (Part 1.5) and Google **Authorized JavaScript origins** (Part 2.3).

---

## Part 5 — Test checklist

1. Serve the folder on `http://127.0.0.1` (or use the live site).
2. Open the app. The splash screen must fade out and the home page must load with prices hidden.
3. Press **Sign in** and create an account with email and password. The business profile step must open. Save it and check the `profiles` row in Supabase.
4. Sign out. Press **Sign in with Google**. Google's account page must open with the app name. Pick the Gmail. The app must come back signed in, and the profile step must open if it is not done.
5. Check **Authentication → Users** in Supabase. The Google user must be listed.
6. Press **Sell**, then open a store. Add one product with an image and publish it. Check the `products` row and the `images` bucket.
7. Sign in with a second account. Open the product, add it to the cart and place an order. Check the order in **Table Editor → orders** and `order_items`. Check the stock went down.
8. As the seller, change the order to Cancelled. The stock must come back.
9. Sign in as the admin account. The **Admin** button must show. Verify or feature a store and remove a listing.
10. Open `https://<your-domain>/store/<slug>` in a new tab. The store page must open.
11. Check the browser console for errors.
12. Run `schema.sql` again on an older project. Open **Businesses** as a guest. The tabs must show and each saved profile must be listed under its account type. Check `business_directory` in **Table Editor**.
13. Open two browsers: buyer and seller. Buyer presses **Message** on a seller. Seller replies in Seller Centre → Messages. Buyer must see the reply within 5 seconds. Add a product with a unit and check "Estimated quantity" on the product page.

## Common errors

| What you see | What it means | Fix |
| --- | --- | --- |
| "Connect your backend" page | `SB_URL` or `SB_KEY` is empty. | Fill both at the top of the script in `index.html`. |
| `redirect_uri_mismatch` on Google's page | The redirect address does not match Google's list. | Add `https://tdooarlsdyeeqghhduzt.supabase.co/auth/v1/callback` under **Authorized redirect URIs**, exactly. |
| CORS error when pressing the Google button | The code used `fetch` for the sign-in address. | Use `location.href` as in Part 3.2. |
| Google says the app is not verified | The app is in Testing and the Gmail is not a test user. | Add the Gmail under **Test users**, or press **Publish app**. |
| User signs in, then lands on the home page | The saved `redirect_to` address is wrong, or the hash was not read. | Check `redirect_to` uses `location.origin + location.pathname`, and `takeHash()` runs at the start of `boot()`. |
| "Account created. Check your email..." | Email confirmation is on. | Confirm the email, or switch **Confirm email** off for a pilot. |
| Profile step opens every time | Saving the profile failed. | Check the profile update/select policies and the `profiles` row for that user. |
| Businesses page is empty for signed-in users | The `business_directory` view is missing or no profile is complete. | Run `schema.sql` again and save a profile with business type, main category, town and description. |
| "permission denied for view business_directory" | The select grant for the view is missing. | Run `schema.sql` again. |
| "column products.unit does not exist" | The database was not updated. | Run `schema.sql` again. |
| Admin button does not show | The profile `role` is not `admin`. | Run the SQL in Part 1.7 and reload. |
| Product image upload fails | The file is not JPEG/PNG/WebP, is over 5 MB, or the bucket policy is missing. | Use a smaller JPEG/PNG/WebP. Run `schema.sql` again to restore the storage policies. |
| "Not enough stock for ..." at checkout | Stock ran out or the listing was unpublished. | Ask the seller to add stock. |
| Store link gives a 404 | The host has no rewrite rule. | Keep `_redirects` on Netlify or Cloudflare Pages. On Vercel, add the rewrite. |
| "Order not found" when changing status | The signed-in user does not own that store. | Use the store owner account. |

## Rules to remember

- Never put the Google client secret in `index.html` or any file. It belongs in the Supabase Google provider only.
- Never put the Supabase `service_role` key in `index.html`. Use the publishable key only.
- The Google redirect URI is the Supabase callback, not the app page.
- Add every real address (live and local) to both lists: Supabase **Redirect URLs** and Google **Authorized JavaScript origins**.
- Categories and order statuses are fixed in the code. Change them in `index.html` and in the database checks together if you need to.
- The folder is not a git repository. Keep a copy before big changes.
