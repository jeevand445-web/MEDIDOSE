# Medidose

Local copy of the published [Medidose web app](https://medidose1.ai.studio/), connected to Supabase Auth, Postgres, Realtime, and private document storage.

## Run locally

Requires Node.js 20.12 or later. No package installation is needed.

```sh
npm run dev
```

Open [Medidose on localhost](http://localhost:3000/) and choose **Continue with Google**. Use **Create Account** to choose a caregiver account or request pharmacist access. The three demo buttons still use fictional records stored in the browser.

The local and connected checkouts both use simulated payments. In the demo, the pharmacist's pre-fill button loads a draft for built-in samples. Connected prescription analysis for new uploads requires an analysis endpoint.

## Deploy

The [Vercel project](https://vercel.com/jeevan-3eb2/medidose) is connected to this GitHub repository. Pushes to `main` deploy to [production](https://medidose-five.vercel.app/). Vercel supplies the production Supabase settings documented below.

## Supabase configuration

This workspace's ignored `.env.local` points to the linked Medidose project, where the [database migration](supabase/migrations/20261231191739_medidose_backend_and_authorization.sql) is applied. To connect a different deployment, copy `.env.example` to `.env.local`, enter its URL and publishable key, and apply the migration. Without those two settings, the app runs in demo mode.

| Environment variable | Purpose |
| --- | --- |
| `MEDIDOSE_SUPABASE_URL` | Supabase project URL. |
| `MEDIDOSE_SUPABASE_PUBLISHABLE_KEY` | Browser-safe Supabase publishable key. |
| `PORT` | Listening port. Defaults to `3000`. |
| `MEDIDOSE_HOST` | Listening address. Defaults to `127.0.0.1`. |
| `MEDIDOSE_AI_ENDPOINT` | Optional HTTPS endpoint for connected prescription analysis. |

Enable the Google provider in Supabase Auth. In Google Cloud, set the authorized redirect URI to `https://YOUR_PROJECT_REF.supabase.co/auth/v1/callback`. In Supabase, allow the app callback origins, such as `http://localhost:3000/login`, `http://127.0.0.1:3000/login`, and the deployed site's exact `/login` URL. Start and finish sign-in on the same origin so the browser can complete the PKCE exchange. See the [Google provider setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-google) and [redirect URL guide](https://supabase.com/docs/guides/auth/redirect-urls).

## Pharmacist approval

New pharmacist applicants use a patient profile pending verification. A database administrator can review the request in Supabase under **Table Editor → profiles**, filtering on `pending_pharmacist_approval`. After verifying the applicant's credentials, set that account's `role` to `pharmacist`. The database clears the pending flag and the app opens the pharmacist portal when the profile refreshes. Caregiver access is granted by a patient's invitation and its permission settings.

The [authorization checks](supabase/tests/authorization.sql) cover pharmacist approval, caregiver invitation permissions, prescription privacy, published schedules, and simulated checkout. Run the file with a database owner connection after applying the migration. It rolls back all test records.

The optional analysis endpoint receives the signed-in user's bearer token and a JSON body with `fileBase64`, `mimeType`, `fileName`, and `patientName`. It must validate the session and pharmacist access, then return `{ "extraction": { "summary": "...", "medicines": [...] } }`. The [sample response](demo-prescriptions.mjs) shows the medicine and timing fields.
