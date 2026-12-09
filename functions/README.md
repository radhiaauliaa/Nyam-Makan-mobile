# Chatbot database search function

The callable function discovers Firestore root collections and nested
subcollections dynamically. It skips every collection named `users`, scans the
remaining documents for matches to the question, and returns a bounded context
for Gemini. The full database is searched, but only relevant results that fit
the AI context limit are returned.

Only Firebase Auth users with the server-managed `admin: true` custom claim can
call this function. Do not grant the claim based on a client-editable profile
field.

## Deploy

From the repository root:

```powershell
cd functions
npm install
cd ..
firebase deploy --only functions:getChatbotDatabaseContext
```

The deployment account must be able to deploy Cloud Functions and create or
update the required Google Cloud resources.

## Grant admin access

Use a trusted environment with Google Application Default Credentials for the
`nyam-makaan` project (for example, Cloud Shell or a secured admin workstation):

```powershell
cd functions
npm install
npm run set-admin-claim -- <FIREBASE_AUTH_UID>
```

The claim is set server-side and existing custom claims are preserved. The admin
must sign out and back in (or refresh the ID token) before the claim is present
in callable requests.

## Premium restaurant boost

Premium uses callable functions in `index.js` for owner trial activation,
payment requests, QRIS configuration, and admin payment review. Deploy the
functions from the repository root with:

```powershell
firebase deploy --only functions
```

Admins need the server-managed `admin: true` custom claim described above. In
the app, an admin uploads the platform QRIS from **Manajemen Premium**. Until
that QRIS is configured, owners can use an eligible one-time 7-day trial, but
paid package requests remain disabled.

The callable functions validate restaurant ownership and verified status.
Approved requests extend `restaurants/{id}.boostUntil` by the selected calendar
months; trial eligibility is recorded in `premiumTrialUsed` and
`premiumEverActivated`. Payment requests are stored in `premium_requests` and
remain pending until an admin approves or rejects them. The QRIS image URL is
stored in `app_config/premium`.

The user home screen reads verified restaurant documents and displays active
boosts. In debug builds only, if no boosts are active, it uses up to three
verified restaurants from Firestore as clearly marked demo cards.
