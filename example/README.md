# Rails OAuth2 demo

A database-free Rails 7.2 application using the gem from the parent directory.
It loads only the Rails controller and view stack, with no asset build tools.
Requires Ruby 3.3 or newer (tested with 3.3.4). It signs in through Microsoft, exchanges the authorization
code using `BusinessCentral::Client`, and calls `client.vendors.all`.

## Configure and run

1. Register a Microsoft Entra application with a **Web** redirect URI of
   `http://localhost:3000/oauth/callback`. Configure delegated Dynamics 365 Business
   Central API access (`user_impersonation`), grant the required consent, and create
   a client secret. The signed-in user must have access to the selected company and vendors.
2. Copy `.env.example` to `.env` and replace every placeholder. Use the client secret
   **value**, your tenant and company IDs, and your environment's API URL.
3. From this directory, run:

   ```sh
   bundle install
   set -a
   source .env
   set +a
   bundle exec ruby bin/rails server -b 127.0.0.1
   ```

4. Open <http://localhost:3000> and select **Sign in with Microsoft**. After consent,
   the callback exchanges the code and redirects to `/vendors`, displaying the API result.

The redirect URI must match the registration exactly. This demo uses the gem's
existing tenant-specific `/oauth2/authorize` and `/oauth2/token` endpoints and resource
parameter. It does not use the v2 identity endpoints or a separate OAuth gem.

Tokens stay in a server-side memory session, expire after an hour of inactivity,
and disappear when the server restarts. Run a single server process. Expired access
tokens are refreshed before requesting vendors. Sign-out clears the local demo
session; it does not sign out of Microsoft. This app is intended for local use;
shared deployments need persistent session storage and a stable `SECRET_KEY_BASE`.

## Tests

```sh
bundle exec ruby -Itest test/demo_test.rb
```

Tests stub Microsoft and Business Central HTTP requests; no real credentials are needed.

References: [Rails sessions](https://guides.rubyonrails.org/v7.2/action_controller_overview.html#session),
[Business Central delegated authentication](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-develop-connect-apps).
