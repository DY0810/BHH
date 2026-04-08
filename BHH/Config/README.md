# Config

This directory holds environment-specific configuration that must not be
committed to source control.

## First-time setup

Create `BHH/Config/Secrets.swift` with your Supabase project credentials:

```swift
import Foundation

enum Secrets {
    static let supabaseURL = URL(string: "https://YOUR_PROJECT_REF.supabase.co")!
    static let supabaseAnonKey = "YOUR_SUPABASE_ANON_KEY"
}
```

Both `Secrets.swift` and `Supabase.xcconfig` are gitignored. If you clone
this repository, the Xcode build will fail until you create `Secrets.swift`.

## Where to find your keys

1. Go to <https://supabase.com/dashboard/project/_/settings/api>
2. Copy the **Project URL** into `supabaseURL`
3. Copy the **anon public** key into `supabaseAnonKey`

Never commit the `service_role` key — that is a server-only secret.
