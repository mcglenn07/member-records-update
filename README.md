# Member Records Update

A small web page for barangay staff. Signed-in people see the member list, tap a name, and write what needs updating (new address, misspelled surname, and so on). A clerk exports the pending requests and fixes the master records.

- One file: `index.html`. No build step.
- Data and Google sign-in: Supabase (free plan is enough).
- Hosting: GitHub Pages (free).
- All data protection lives in `schema.sql` (row level security). Hiding buttons is only for looks.

## Files

| File | What it is |
| --- | --- |
| `index.html` | The whole app. |
| `schema.sql` | Database tables and access rules. Run it once in Supabase. Safe to run again. |
| `seed.sql` | Fake test members. Only for a test project, never the real one. |
| `local/` | Tools for testing on your own computer (see the end of this file). Not needed online. |

## Setup (about 30 minutes)

You need a Google account, a GitHub account, and a Supabase account (sign up at supabase.com with GitHub or Google).

### Part A. Supabase

1. Go to [supabase.com/dashboard](https://supabase.com/dashboard) and click **New project**. Pick a name (for example `member-records`), set a database password (save it somewhere safe), choose the region closest to you (Singapore for the Philippines), and click **Create new project**. Wait about two minutes.
2. Open `schema.sql` in a text editor. On the last lines, change `your_email@gmail.com` to **your own Google email, all lowercase**. This makes you the first clerk.
3. In Supabase, click **SQL Editor** on the left, then **New query**. Paste all of `schema.sql` and click **Run**. You should see "Success. No rows returned".
4. Click **Authentication** on the left, then **Sign In / Providers**. Open **Email** and turn **Enable Email provider** off, then **Save**. Also make sure **Allow anonymous sign-ins** is off. Now Google is the only way in.
5. Keep this tab open. Click **Google** in the same list. Copy the **Callback URL** it shows. It looks like `https://abcdefgh.supabase.co/auth/v1/callback`. You need it in Part B.

### Part B. Google sign-in

6. Go to [console.cloud.google.com](https://console.cloud.google.com). At the top, click the project picker, then **New project**. Name it `Member Records` and click **Create**. Make sure the new project is selected.
7. In the search bar, type **Google Auth Platform** and open it. Click **Get started**. Fill in the app name (`Member Records Update`) and your email as support email. Choose **External** as the audience. Add your email as the contact. Agree and click **Create**.
8. Go to **Audience** and click **Publish app**, then **Confirm**. If you skip this, only test users you list by hand can sign in. The app only asks for name and email, so Google does not need to review it.
9. Go to **Clients** and click **Create client**. Choose **Web application**.
   - Under **Authorized JavaScript origins**, add `https://YOUR-GITHUB-NAME.github.io` (your GitHub username, lowercase, no slash at the end).
   - Under **Authorized redirect URIs**, paste the Supabase **Callback URL** from step 5.
   - Click **Create**. Copy the **Client ID** and **Client secret**.
10. Back in Supabase (**Authentication** > **Sign In / Providers** > **Google**), turn on **Enable Sign in with Google**, paste the Client ID and Client secret, and click **Save**.

### Part C. Put your project details into the page

11. In Supabase, click **Project Settings** (gear icon), then **Data API**, and copy the **Project URL**.
12. Still in Project Settings, click **API Keys**. Copy the **Publishable key** (starts with `sb_publishable_`). If you only see the older keys, copy the **anon public** key instead.
    **Never** copy the `secret` or `service_role` key into the page or into GitHub. That key skips every access rule.
13. Open `index.html` in a text editor. Near the bottom, find these two lines and paste your values between the quotes:

    ```js
    var SUPABASE_URL = "PASTE_PROJECT_URL";
    var SUPABASE_KEY = "PASTE_PUBLISHABLE_OR_ANON_KEY";
    ```

    Save the file. The publishable key is meant to be public. The rules in `schema.sql` protect the data.

### Part D. Put it online with GitHub Pages

14. The code lives in a public GitHub repository (free GitHub Pages needs a public repository; the data itself stays private in Supabase). If you are starting fresh, click **New repository** on GitHub, set it to **Public**, and upload these files. The test files (`seed.sql`, `local/`) hold only fake data and are harmless there.
15. Put your edited `index.html` on GitHub: open `index.html` in the repository, click the pencil icon, paste the two values from step 13, and click **Commit changes**. (Or commit and push from your computer.)
16. In the repository, go to **Settings** > **Pages**. Under **Branch**, choose `main` and `/ (root)`, then **Save**. After a minute the page shows your address, for example `https://your-github-name.github.io/member-records-update/`.

### Part E. Tell Supabase where the page lives

17. In Supabase, go to **Authentication** > **URL Configuration**.
    - **Site URL**: your full page address from step 16, for example `https://your-github-name.github.io/member-records-update/`.
    - **Redirect URLs**: click **Add URL** and add the same address. Click **Save**.
18. Turn on the blocklist sign-in check: go to **Authentication** > **Hooks**, click **Add hook**, and choose **Customize Access Token (JWT) Claims**. Pick **Postgres**, schema `public`, function `custom_access_token_hook`, then click **Create hook**. Now blocked emails cannot finish signing in at all. (Without this step, blocked people can still sign in to Google but only see "This account is blocked" and no data.)

### Part F. Try it

19. Open your page address on your phone. Tap **Sign in with Google** and choose the email you put in `schema.sql`.
20. Tap **Clerk tools** > **Import members**. Paste rows copied from Excel (Surname, First name, Barangay) or choose a CSV file, then tap **Import**. A header row is fine. Importing the same list again does not create duplicates and does not touch saved requests.
21. Tap **Who can sign in**. Add the staff emails, one per line, as **Member** or **Clerk**, then tap **Add**. Each person can now sign in with that Google account. Anyone else sees "Not on the list".

## Daily use

- **Staff**: search or pick a barangay, tap a name, write what needs updating and your name, tap **Save request**. Your name is remembered on that phone.
- **Clerk**: **Clerk tools** > **Update requests** shows pending requests grouped by barangay and member. Use **Download CSV** (opens correctly in Excel, including ñ) or **Copy for Excel**. After updating the master records, tap **Mark shown as done**. Tick **Include requests already marked done** to see older ones.
- **Incomplete request**: tap the member's name in **Update requests** (or open the member), tap **Needs more info**, write what is missing, and tap **Send back**. The helper sees your note on that member's page and can send a complete request. Tick **Include requests sent back for more info** to see these again. Use **Delete** only for spam or mistakes.
- **Blocking someone**: **Clerk tools** > **Blocked**. Add their Google email (and a reason if you like) and tap **Block**. They lose access to the data right away, and a phone that is already signed in is cut off within an hour. Blocking wins even if the email is still on the sign-in list. Tap **Unblock** to undo. A clerk cannot block their own email.

## Good to know

- Supabase pauses free projects after about a week with no visits. If the page says it could not load, open the Supabase dashboard and click **Restore project**.
- To change the rules later, edit `schema.sql` and run all of it again in the SQL Editor. Your data stays.
- A clerk cannot remove or demote their own email. Ask another clerk to do it, or edit the `app_users` table in Supabase (**Table Editor**).
- Cells in the export that start with `=`, `+`, `-` or `@` get a leading `'` so Excel shows them as text instead of running them as formulas.

## Testing on your own computer (optional)

This runs a stand-in for Supabase in Docker, so you can try everything without touching the real project. Google sign-in cannot run locally, so a test page lets you sign in as a fake clerk, member, or outsider instead.

1. Install and open [Docker Desktop](https://www.docker.com/products/docker-desktop/), and install [Node.js](https://nodejs.org).
2. In a terminal, in this folder, run:

   ```bash
   bash local/start.sh
   ```

   It creates a fresh database, loads `schema.sql` and `seed.sql`, and runs 62 access-rule tests. Every line should start with `PASS`.
3. Run:

   ```bash
   node local/dev-server.mjs
   ```

4. Open [http://localhost:8080/local-login.html](http://localhost:8080/local-login.html) and pick a test user.

Run `bash local/start.sh` again any time to start over with clean data. To stop the database: `docker rm -f mru-db mru-rest`.
