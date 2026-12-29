# BusinessLink Marketplace

Single-file web app for **BusinessLink Marketplace** — buy and sell across Zimbabwe. Buyers, sellers and admins use real accounts. Listings, orders and messages are stored in a Supabase database.

- No build step. The whole app is one file: `index.html` (HTML, CSS and JavaScript inside).
- No fixed live address is written in the files. Store links use the host that serves the page (`/store/<store-slug>`).
- Setup steps are in `SETUP.md`.

## Pages and views

The app is one page. JavaScript switches the view inside it. The header shows **Shop**, **Sell**, and **Admin** (admin only) for signed-in users, and **Sign in** for guests.

| View | What it shows |
| --- | --- |
| Home | Hero ("Buy from wholesalers across Zimbabwe"), the ten categories, wholesalers and suppliers, Featured products, Newest listings, Local listings, and a "Sell on BusinessLink" strip. |
| Marketplace | Product grid with filters (category, max price, location, condition, seller type, listing type) and sort (most popular, newest, price low to high, price high to low). |
| Categories | The ten fixed categories with the number of listings in each. |
| Local listings | The Marketplace filtered to local pickup or meet-up items. |
| Wholesalers | Stores whose seller type is a wholesaler, supplier, manufacturer or distributor. |
| Businesses | Public list of supplier, wholesaler and retailer profiles. Tabs for All, Suppliers, Wholesalers and Retailers, search box, location filter, product count, View profile and Message buttons. Guests can browse it. |
| Wishlist | Products the user saved with the heart button. |
| Product detail | Photo gallery, price, wholesale price, estimated quantity with unit, condition, seller details, quantity box, Add to cart, Buy now, Message seller, and similar products. |
| Store page | A seller's public business profile at `/store/<slug>`: business type badge, banner, about, hours, delivery and collection details, policies, products, Save seller and Message buttons. |
| Cart | Lines with quantity +/-, remove, subtotal, estimated delivery by store and estimated total. |
| Checkout | Name, phone, address, Delivery or Collection, order summary, Place order. Payment is arranged with the seller. |
| Messages | Buyer and seller chat per conversation, about a product or the store in general. A buyer sends a chat request first; the business accepts it before both sides can chat. Pending requests show a badge on the Seller Centre Messages tab. New messages show within 5 seconds while the chat is open. |
| My account | Orders with a status bar, profile and delivery address (saves as you type), Recently viewed, Saved sellers. |
| Sign in / Create account | Email and password, or **Sign in with Google**. Create account is two steps: organisation name and business type, then email and password. |
| Business profile step | Opens after sign in until saved. Choose the account type (Supplier, Wholesaler or Retailer), then add business name, main category, town or city, phone, registration number and short description. |
| Open your business profile | Opens right after the profile step when the user has no profile yet. Name, business type, category, location, phone, email, registration number and description are prefilled from the profile step. |
| Seller Centre | Overview, Products, Orders, Store, Promotions, Messages. |
| Admin | Platform administration: store and listing totals, verify, feature, suspend or reinstate stores, remove or restore listings. |

## Features

### Accounts and sign-in
- Supabase email + password sign-up and sign-in. Sign-up saves the organisation name and business type, then asks for email and password.
- **Sign in with Google** button on the sign-in screen and on step 2 of create account. It has the Google logo and the same full width as the main button.
- After sign in, the account type is kept on the profile: **Supplier**, **Wholesaler** or **Retailer**. The profile step uses three choice cards with a short explanation for each type.
- Google sign-in is a direct page change to `https://tdooarlsdyeeqghhduzt.supabase.co/auth/v1/authorize?provider=google&redirect_to=<page address>`. A `fetch` call gave a CORS error on the redirect to Google, so the app uses `location.href`.
- Before leaving for Google, the app keeps the pending sign-up details (organisation, business type, and where the user was going) in `sessionStorage` (`bl_oauth`).
- On return, `takeHash()` reads `access_token` and `refresh_token` from the address hash, saves the session, takes the user id from the token, and cleans the address with `history.replaceState`. `boot()` then restores the pending step and fills the profile name and business type if they are empty.
- The session is kept in `localStorage` (`bl_sess`) so it survives a reload. `refresh()` gets a new token with the refresh token when the old one is near its end.
- Sign out clears the session and any loaded private data.

### Buyer features
- Guests can see product pictures and names only. Prices and details open after sign in. A sign-in card ("Sign in for wholesale prices") slides in after 60 seconds on a visit, shown once per session (`bl_card_seen`).
- Prices in USD. Sale prices show the old price crossed out. Wholesale price applies when the cart quantity reaches the minimum order quantity.
- Cart is kept on the device (`bl_cart`). Recently viewed products are kept too (`bl_recent`).
- Wishlist and saved sellers are stored in Supabase. They need a signed-in account.
- Orders are split by store. Delivery fee is added per store that delivers. Local listings are pickup or meet-up only.
- Orders show a status bar with seven steps: Pending confirmation, Confirmed, Processing, Ready for collection, Dispatched, Delivered, Cancelled. Buyers see "pay the seller directly".
- Messages with the seller open from a product, a store page or the Businesses page. If a guest presses **Message**, the app asks them to sign in, then opens the chat with that seller. A seller cannot message their own profile.
- A chat request is sent first. The buyer sees "Request sent". The business sees a "Chat request" badge in Seller Centre and can Accept or Decline it. After Accept, both sides can chat.

### Seller features
- Each account can open one store. The slug is made from the store name. If it is taken, a short suffix is added.
- Store settings save as you type: name, seller type, category, location, phone, email, hours, delivery fee, registration number, description, policies, delivery and collection switches, accent colour (four blues), and a logo upload. A live preview switches between desktop and mobile.
- Verification: a store starts as "Not verified". The seller can press **Request verification**, which sets it to pending for an admin to review. Individual sellers can sell without it.
- Seller Centre Overview: order value, total orders, products listed, active listings, a 7-day order-value bar chart, notifications for orders waiting and low stock (under 10), and recent orders.
- Products: add or edit a product with name, category, price, sale price, stock, minimum order quantity, wholesale price, condition, delivery or local fulfilment, up to 10 images and a description. Save as draft or publish. Images are shrunk on the phone or computer to at most 1000 px and uploaded to Supabase Storage.
- Orders: see each order, its items, delivery fee and buyer details. Change the status from a drop-down. A cancelled order puts stock back.
- Promotions: feature a product (shows on the home page) and add or remove a 10% discount.
- Messages: read and answer buyer conversations. Pending chat requests show a badge next to Messages in the Seller Centre menu. The seller can Accept or Decline each request.

### Admin features
- The **Admin** button shows only when `profiles.role = 'admin'`.
- Totals: stores, verification requests, listings, published listings.
- Stores table: Verify or Remove verification, Feature or Unfeature, Suspend or Reinstate, with the registration number shown.
- Listings table: Remove listing or Restore. A removed listing is marked `moderated` and archived, and the seller cannot re-publish it.
- Admins cannot read orders or messages. The database rules keep them private to the buyer and seller.

### App behaviour
- Splash screen while the app loads, with a fade-out.
- Skeleton loaders: the home page shows placeholder cards for categories, featured products and newest listings while data loads. Other pages show a title bar and eight placeholder cards.
- Toasts for success and error messages.
- A background check every 30 seconds reloads the signed-in user's data, but not while typing in a field or when the tab is hidden.
- Page fade-in on view changes. Enter or Space opens product cards for guests with the keyboard.
- The Marketplace search box appears in the header while shopping, with a location filter.
- SEO and sharing tags: title, description, Open Graph image (`og-image.png`, 1200×630), Twitter card, a blue store icon as the favicon, and `robots.txt`.

## Supabase

Project ID: `tdooarlsdyeeqghhduzt`. Address: `https://tdooarlsdyeeqghhduzt.supabase.co`. The address and publishable key are at the top of the script in `index.html` (`SB_URL`, `SB_KEY`). Only the publishable key is in the app. Never put the `service_role` key in `index.html`.

`schema.sql` builds the database, the security rules and the image bucket. It is safe to run again.

### Tables

| Table | What it holds | Who can use it |
| --- | --- | --- |
| `profiles` | One row per account: name, phone, address, business type (`Retailer`, `Wholesaler` or `Supplier`), main category, town, registration number, description, `profile_done`, and `role` (`user` or `admin`). | A user reads and updates their own row. A trigger makes the row on sign-up. Only admins (or the SQL editor) can change `role`. The `business_directory` view shows only business details (no address or role). |
| `stores` | One row per seller store: owner, slug, name, seller type, category, description, location, phone, email, hours, policies, registration number, accent colour, logo, delivery and collection switches, delivery fee, verification (`none`, `pending`, `verified`), status (`active`, `suspended`), featured. | Anyone reads active stores. The owner creates and updates their own store. An admin can verify, feature, suspend and delete. A trigger blocks owners from changing those fields. |
| `products` | Listings: store, name, description, category (0–9), price, sale price, stock (quantity available, estimated), unit (box, kg, piece), minimum order quantity, wholesale price, condition, fulfilment (`delivery` or `local`), up to 10 image URLs, status (`draft`, `pending`, `published`, `archived`), featured, moderated. | Anyone reads published products of active stores. The store owner adds, edits and deletes. An admin can remove or restore. A trigger stops the owner from changing `moderated` or the store. |
| `orders` | Orders: store, buyer, buyer name, phone, address, method (`Delivery` or `Collection`), status (0–6), delivery fee, payment status (default `unpaid`). | The buyer and the store owner only. No direct inserts or updates: only the two functions below. |
| `order_items` | Lines per order: product, product name, quantity, price at the time of order. | The buyer and store owner of the order. |
| `threads` | One conversation between a buyer and a store, about a product or general. | The buyer and the store owner. |
| `messages` | Messages in a thread: sender, body (1–2000 characters). | The buyer and store owner of the thread. |
| `wishlist` | Saved products per user. | The owner only. |
| `saved_sellers` | Saved stores per user. | The owner only. |

### Functions and triggers

| Name | Type | What it does |
| --- | --- | --- |
| `is_admin()` | Function | True when the signed-in user has `role = 'admin'`. |
| `owns_store(sid)` | Function | True when the signed-in user owns that store. |
| `in_thread(tid)` | Function | True when the signed-in user is the buyer or the store owner of that thread. |
| `handle_new_user()` | Trigger on `auth.users` | Makes a `profiles` row for each new account, using the name, phone and business type from sign-up. |
| `guard_profile()` | Trigger on `profiles` | Stops non-admins from changing `role`. |
| `guard_store()` | Trigger on `stores` | Stops non-admins from changing verification, status, featured, owner or slug. On insert it forces a new store to active, not featured, not verified. |
| `guard_product()` | Trigger on `products` | Stops non-admins from changing `moderated` or the store. Keeps a moderated listing archived. |
| `place_order(p_items, p_name, p_phone, p_address, p_method)` | Function (RPC) | Re-checks stock, prices and delivery rules on the server, splits the cart by store, makes the orders and order lines, reduces stock and sets the delivery fee. Buyers cannot set prices. |
| `set_order_status(p_order, p_status)` | Function (RPC) | The store owner changes the order status. A cancelled order puts the stock back. A cancelled order cannot be changed again. |
| `product_sales()` | Function (RPC) | Public sales totals per product, used for "Most popular" sorting. No buyer details. |

### Views

| Name | What it shows | Who can use it |
| --- | --- | --- |
| `business_directory` | One row per business profile with `profile_done = true`: name, business type, main category, town, phone, description, registration number, plus the linked active store (id, name, slug, logo, accent, verification, location) and the number of published products. | Anyone, signed in or not. It exposes only business details, not the delivery address or role. |

### Storage

| Bucket | What it holds | Rules |
| --- | --- | --- |
| `images` | Product photos and store logos. | Public bucket, 5 MB limit, JPEG, PNG or WebP only. A signed-in user can upload and delete only inside a folder named with their own user id. |

### Row Level Security (RLS)

RLS is on for all nine tables. Anonymous visitors can read active stores and published products only. Private data (orders, order items, threads, messages, wishlist, saved sellers) needs a login and is limited to the owner or the store owner. The full policies are in `schema.sql`.

## Tools and services used

| Tool | Used for |
| --- | --- |
| HTML, CSS and vanilla JavaScript | The whole app in one `index.html`. No framework and no build step. |
| Supabase (project `tdooarlsdyeeqghhduzt`) | Accounts and Google sign-in (Auth), all tables over REST, the `place_order`, `set_order_status` and `product_sales` functions, and the `images` storage bucket. |
| Google Cloud Console (Google OAuth) | The "Sign in with Google" button for buyers and sellers. |
| Supabase SQL editor | Runs `schema.sql` to build and update the database. |
| Static host with redirects (Netlify or Cloudflare Pages) | Hosts the folder. `_redirects` makes `/store/<slug>` open `index.html`. On Vercel, add a rewrite from `/store/(.*)` to `/index.html`. |
| `robots.txt`, `og-image.png` | Search engines and link previews. |

## Updates so far

The folder is not a git repository. Dates come from the file times.

**Dec 2026 (build)**
- Single-file app `index.html` with buyer, seller and admin views.
- Chat requests added: buyer sends request, business accepts/declines via Seller Centre → Messages. Pending requests show a badge next to Messages in the menu.
- Messages layout updated on mobile: chat fills viewport height, back arrow returns to list.
- Seller Centre Messages badge for pending requests.
- Profile setup only shows when account has no store yet.
- Marketplace filters reduced to Category and Condition.
- Desktop left-pinned menu (240px, 100% height).
- `schema.sql`: nine tables, RLS policies, guard triggers, `place_order`, `set_order_status`, `product_sales`, and the `images` bucket.
- Business profile step added after first sign in (`business_type`, `main_category`, `town`, `reg_number`, `description`, `profile_done` columns on `profiles`).
- Account type added to the profile step as three choice cards: Supplier, Wholesaler, Retailer. After saving, the business profile opens with the details prefilled.
- **Businesses** page added for everyone, with type tabs (All, Suppliers, Wholesalers, Retailers), search, location filter, product count, View profile and Message.
- Business type badge on store pages, and the Wholesalers page now also includes profiles with type Wholesaler or Supplier.
- Product unit field (`products.unit`) and "Quantity available (estimated)" label on the product form. Product pages show "Estimated quantity: 50 box" for example.
- Chat starts from the Businesses page, store page or product. Guests sign in first, then the chat opens. Open chats refresh every 5 seconds and scroll to the newest message.
- Store links via `/store/<slug>` with `_redirects`.
- Skeleton loaders on the home page and other views.
- Splash screen with a fade-out.
- Back button removed from the header.
- Font sizes adjusted across the app.
- **Sign in with Google** added to the sign-in screen and step 2 of create account, using a direct page change to Supabase. Buttons are the same full width.
- Sign-in card after 60 seconds on the home area.
- `og-image.png`, `robots.txt`, meta and social tags added.
- README and setup steps written.

## Project files

Main files: `index.html` (the app), `schema.sql` (database, rules, storage), `_redirects` (store route rewrite), `robots.txt`, `og-image.png`.

## Run and check

Open `index.html` in a browser, or serve the folder with any static server. The app needs `http://127.0.0.1` or `https://` for Google sign-in to return correctly. Store links like `/store/<slug>` need the `_redirects` rule, which works on Netlify and Cloudflare Pages.

There is no build step and no script to compile. To check the JavaScript, open the browser console; errors show there. A quick check: sign up, save the business profile, open a store, add a product, and place a test order with a second account.

## Notes

- Never put the Google client secret or the Supabase `service_role` key in `index.html` or any file in this folder. The client secret stays in the Supabase dashboard.
- Payments are not included. Orders start as `unpaid`. The place for an online payment (for example EcoCash through Paynow) is marked `PAYMENT HOOK` in the order submit code, and needs a server-side function.
- Not included yet: reviews and ratings, reporting a store, editing categories (fixed in the code), email or SMS notifications, rate limiting, payments.
- Setup steps are in `SETUP.md`.
