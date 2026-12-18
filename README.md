# BusinessLink Marketplace: live build

This copy of `index.html` is already pointed at the BusinessLink Supabase project, and the schema is applied. To reuse it with another project, put that project's URL and publishable key into `SB_URL` and `SB_KEY`.

Three parts: `index.html` (the whole app in one file), `schema.sql` (database, security rules and image storage) and a free Supabase project that runs them. Customers, sellers and admins use real accounts, and every listing, order and message is stored in your own database.

## Set up (about 15 minutes)

1. Create a project at supabase.com.
2. Open the SQL editor, paste the contents of `schema.sql` and run it.
3. In the project's API settings, copy the Project URL and the anon (publishable) key. Paste them into `SB_URL` and `SB_KEY` at the top of the script in `index.html`. Never put the service_role key in this file.
4. In Authentication, open the Email provider settings. For a pilot, switch off "Confirm email" so people can sign up and shop straight away. For launch, keep it on and set your site address in the URL settings.
5. Host this folder on Netlify, Cloudflare Pages or any static host. The `_redirects` file makes store links such as `/store/agro-feeds` open the right store. On Vercel, add a rewrite from `/store/(.*)` to `/index.html`.
6. Open your site and create your account. Then make yourself an admin by running this in the SQL editor:

```sql
update public.profiles set role = 'admin'
where id = (select id from auth.users where email = 'you@example.com');
```

An Admin button now appears in the header.

## How it works

- Anyone can browse. Signing in is needed to order, message, save items or sell.
- Each account can open one store (Sell, then Open your store). Individuals need no documents. Businesses can add a registration number and request verification, which admins approve.
- One product record feeds the store page, its category, search and the home page. Stock goes down when an order is placed and comes back if the seller cancels it.
- Orders are created by a database function that re-checks stock, prices and delivery rules on the server, so buyers cannot change prices.
- Admins can verify, feature and suspend stores and remove listings. They cannot read orders or messages.

## Payments (EcoCash and others)

Not included. Orders are saved as `unpaid`, and buyer and seller settle directly (cash or mobile money on delivery or collection).

To take EcoCash online you need a merchant account with a payment gateway. Paynow is the usual route in Zimbabwe and supports EcoCash, and Econet also offers merchant integration directly. The gateway's secret key must stay on a server, so add a Supabase Edge Function that starts the payment for an order and, when the gateway confirms, sets `payment_status = 'paid'` on that order. In `index.html`, search for `PAYMENT HOOK` to see where it plugs in.

## Not included yet

Reviews and ratings, reporting a store, editing categories (they are fixed in the code), email or SMS notifications, rate limiting, and payments.
