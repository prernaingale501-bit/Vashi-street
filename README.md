# vashistreet storefront

## Website

**[Open Vashistreet on GitHub Pages](https://prernaingale501-bit.github.io/Vashi-street/)**

To publish the site, enable GitHub Pages in the repository’s **Settings → Pages** and select **GitHub Actions** as the build and deployment source. After that one-time setup, pushes to `main` deploy through `.github/workflows/deploy-pages.yml`.

React, Vite, and Redux Toolkit marketplace demo for vashistreet. The current storefront still uses browser local storage for app state; the Supabase migration below is the first backend foundation and does not yet connect the UI to a live database.

## Supabase foundation

The initial marketplace schema and row-level security policies are in `supabase/migrations/202612020001_marketplace_core.sql`. It creates profiles, vendor applications and documents, stores, catalog, customer carts and addresses, parent orders and vendor suborders, payment records, commissions, payouts, reviews, returns, refunds, notifications, banners, support tickets, settings, and audit logs.

To apply it, install the Supabase CLI, create a Supabase project, then run:

```sh
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase db push
```

The migration intentionally does not let browsers create orders or mark payments complete. Those operations need trusted Edge Functions that validate current prices, inventory, coupon rules, and Razorpay signatures. No project URL, anon key, Razorpay credentials, or Edge Functions are configured in this repository yet. Never put a Supabase service-role key or Razorpay secret in frontend environment variables.

## Run locally

```sh
npm install
npm run dev
```

Create a production build with `npm run build` and preview it with `npm run preview`.

## Demo sign-ins

- Shopper: `aarohi@example.com` / `demo123`
- Seller: `vendor@vashistreet.in` / `vendor123`
- Admin: `admin@vashistreet.in` / `admin123`

Seller applications and new product listings enter the admin review queue. The catalog is limited to fashion, beauty, accessories, gifts, and home decor.
