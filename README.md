# Appcircle _AppSweep Mobile Security Testing_ component

Scan your Android app using AppSweep

## Required Inputs

- `AC_APPSWEEP_API_KEY`: API Key. AppSweep API key.
- `AC_APPSWEEP_VARIANT`: Variant. Android build variant.

## Optional Inputs

- `AC_PROJECT_PATH`: Project Path. Specifies the project folder. Defaults to the current directory.

## Output Variables

- `AC_APPSWEEP_URL`: AppSweep upload URL. Direct link to the scan results on AppSweep website.

## Running tests

Unit tests use RSpec and the Ruby standard library only (no Gemfile or Bundler).

```bash
gem install rspec
ruby test/test_main.rb
```

The run prints one line per test and a line coverage report for `main.rb` at the end. Tests never run Gradle, never use the network, and only write inside a temporary directory.
