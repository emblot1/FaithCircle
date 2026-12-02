# Faith Circle — Go-Live Guide

Everything runs in the cloud on free plans. Nothing is hosted on your PC.

| Piece | Where it lives | Free plan | Paid step when you grow |
|---|---|---|---|
| Code | GitHub (private repo) | Free | — |
| Website + member app + admin | Cloudflare Pages (`public/` folder) | Free, unlimited bandwidth for static files | $0 for a long time |
| Database + logins | Supabase (Postgres) | Free: 2 projects, 500 MB database, 50,000 monthly active users | Pro, about $25/mo: no pausing, daily backups |
| Keep-alive | GitHub Actions | Free | — |

Every push to GitHub redeploys the site automatically in about 30 seconds.

**Pages on the site**
- `/` is the public landing page.
- `/app.html` is the member app. It installs on iPhone, Android and desktop.
- `/admin.html` is the church-admin console. Site-wide tools appear only for you.

---

## Step 1: Create the database (Supabase, about 10 minutes)

1. Go to **supabase.com**, sign in with GitHub, and click **New project**.
   - Name it `faith-circle` and choose region **West US (Oregon)**.
   - Save the database password in your password manager.
2. When the project is ready, open **SQL Editor > New query**. Paste all of `supabase/schema.sql` and click **Run**. You should see "Success."
3. Open **Authentication > Sign In / Providers > Email**:
   - Turn **Confirm email OFF** for the pilot. Supabase's built-in email only delivers to your own Supabase team, and it is capped at a few messages an hour. Church-admin approval already gates who gets in.
   - Leave Email sign-in **ON**.
4. Open **Authentication > URL Configuration**. You'll fill this in after Step 3, once you know your site address:
   - **Site URL:** `https://faith-circle.pages.dev`, or your custom domain.
   - **Redirect URLs:** add `https://faith-circle.pages.dev/**`.
5. Open **Project Settings > API Keys** and copy two values:
   - **Project URL**, which looks like `https://abcdxyz.supabase.co`
   - the **anon / publishable key**

   The anon key is meant to be public, because the database rules protect the data. Never use the `service_role` or secret key in the website.

## Step 2: Put the code on GitHub (about 5 minutes, all in the browser)

1. On **github.com**, create a **New repository** named `faith-circle` and set it to **Private**.
2. Click **uploading an existing file** and drag in the `public` and `supabase` folders plus `SETUP.md`. Then click **Commit**.
3. In the repo, open `public/assets/config.js` and click the **pencil icon**. Paste your Project URL and anon key, then commit.
4. Add the keep-alive job. Go to **Actions > set up a workflow yourself**, name the file `keepalive.yml`, and paste the contents of `.github/workflows/keepalive.yml`. Commit it.
5. Add the job's secrets under **Settings > Secrets and variables > Actions > New repository secret**:
   - `SUPABASE_URL`, set to your Project URL
   - `SUPABASE_ANON_KEY`, set to your anon key

   Then go to **Actions > Keep database awake > Run workflow** once. It should turn green.

## Step 3: Publish the site (Cloudflare Pages, about 5 minutes)

1. On **dash.cloudflare.com**, sign up for free and go to **Workers & Pages > Create > Pages > Connect to Git**.
2. Pick the `faith-circle` repo and use these settings:
   - **Framework preset:** None
   - **Build command:** leave empty
   - **Build output directory:** `public`
3. Click **Save and Deploy**. Your site will be live at `https://faith-circle.pages.dev`, or a similar name.
4. Go back to Supabase Step 1.4 and enter that address.

## Step 4: Make yourself the site admin

1. Open `https://<your-site>/app.html`, create your account, and start your own church. You become that church's admin automatically.
2. In Supabase **SQL Editor**, run `supabase/make-me-site-admin.sql` with your email filled in.
3. Open `https://<your-site>/admin.html`. You'll see **All churches** in the menu.

## Step 5: Test with someone else

- [ ] On a second phone, create an account and join with your church code. It should show "Waiting for approval."
- [ ] In admin, go to **Members** and approve them. They now see the directory.
- [ ] They list a business, and you leave a review. Then hide the review in admin and confirm it disappears for them.
- [ ] On iPhone, open the app in Safari and choose **Share > Add to Home Screen**. On Android, choose **Install app**.

---

## Before you open it to real churches

1. **Custom email (needed for password resets).** Create a free account with an email sender such as Resend or Brevo. Enter its SMTP details in Supabase under **Authentication > Emails > SMTP Settings**. Then you can turn **Confirm email** back on.
2. **Custom domain** (about $10–12 a year). In Cloudflare Pages, use **Custom domains > Set up**. Update the Supabase Site URL to match.
3. **Upgrade Supabase to Pro (about $25/mo)** once real people depend on it. It adds daily backups and removes the pause risk. It's a single click and needs no code change.

## How you move up later without rebuilding

- **Website:** it's plain static files in `public/`. Any host works, including Netlify, Vercel, AWS S3 + CloudFront and Azure Static Web Apps. Point the new host at the same GitHub repo with output folder `public`.
- **Database:** it's standard Postgres.
  - Step 1: Supabase Free.
  - Step 2: Supabase Pro.
  - Step 3: bigger Supabase compute add-ons as usage grows.

  To leave Supabase entirely, `pg_dump` moves the data to any Postgres host (Neon, AWS RDS, Google Cloud SQL). Logins would then need a new sign-in provider, so plan on staying with Supabase Pro for a long while.
- **App stores:** wrap `public/` with Capacitor to ship real iOS and Android apps from the same code. Apple charges $99 a year, and Google charges $25 once.
- **Only one file holds connection settings:** `public/assets/config.js`. Point it at a new project and redeploy.

## Who can do what (enforced in the database, not just the screens)

| | Not signed in | Pending | Member | Church admin | Site admin (you) |
|---|---|---|---|---|---|
| See the church's listings and reviews | — | — | ✓ | ✓ (hidden ones too) | every church |
| List a business / review others | — | — | ✓ (one review each, never their own) | ✓ | ✓ |
| Approve, block or remove members; make admins | — | — | — | ✓ (own church) | every church |
| Hide or delete listings and reviews | — | — | own only | ✓ | ✓ |
| Change the church name or invite code | — | — | — | ✓ | ✓ |
| Pause a whole church | — | — | — | — | ✓ |

## Watch-outs
- **GitHub pauses scheduled jobs** in a repo with no commits for 60 days. If that happens, click **Enable workflow** under Actions. Upgrading to Supabase Pro makes the keep-alive job unnecessary.
- **Free Supabase has no automatic backups.** Until you're on Pro, use **Database > Backups** or export tables occasionally.
