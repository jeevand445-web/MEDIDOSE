# Medidose

Local copy of the published [Medidose web app](https://medidose1.ai.studio/). It uses the published browser bundle and stylesheet, with runtime backend configuration and a local server for the demo endpoints.

## Run locally

Requires Node.js 20 or later. No package installation is needed.

```sh
npm run dev
```

Open [Medidose on localhost](http://127.0.0.1:3000/). Choose **Open Patient Demo**, **Open Caregiver Demo**, or **Open Pharmacist Demo**. Demo records and edits are stored in the browser. Clearing this site's browser data resets the demo.

The local server simulates checkout and returns a receipt for test orders. The pharmacist's **Pre-fill with AI** button loads a deterministic editable draft for the built-in sample prescriptions. Other demo uploads use the manual review workflow.

## Connect an authorized backend

The public deployment provides compiled browser assets. Its original source project, private database schema and records, storage policies, and server functions are separate from this copy.

For account sign-in, sign-up, password recovery, and shared data, configure a compatible Supabase deployment with the app's schema, row-level policies, authentication redirects, and private `documents` storage bucket. The connected checkout also expects the `create-payment` and `verify-payment` Edge Functions.

| Environment variable | Purpose |
| --- | --- |
| `PORT` | Listening port. Defaults to `3000`. |
| `MEDIDOSE_HOST` | Listening address. Defaults to `127.0.0.1`. |
| `MEDIDOSE_SUPABASE_URL` | URL of the authorized compatible Supabase project. |
| `MEDIDOSE_SUPABASE_PUBLISHABLE_KEY` | Its browser-safe `sb_publishable_` key. |
| `MEDIDOSE_AI_ENDPOINT` | Optional HTTPS API endpoint for connected prescription analysis. |

The connected analysis endpoint receives the user's bearer token and a JSON body with `fileBase64`, `mimeType`, `fileName`, and `patientName`. It must validate the token and pharmacist access, then return `{ "extraction": { "summary": "...", "medicines": [...] } }`. See [the local demo response](demo-prescriptions.mjs) for the medicine and timing-slot fields. The default demo runs without external database, payment, or prescription analysis credentials.
