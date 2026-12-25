# Receptdatabasen SPA

## Setup

- Active the nix shell (`nix develop` / `direnv allow`).
- `npm install` (on first setup only)

## Develop

Run it in dev mode with: `npm run start`

## Build

- `npm run build`

Use elm-review to find and remove dead code: `npx elm-review --fix`.

Use `elm-test` to run the unit tests.

After changing `elm.json`, run `elm2nix convert > elm-srcs.nix` and `elm2nix snapshot`, which the Nix build needs.

[Parcel](https://parceljs.org/) is used to bundle the app for prod and to provide a nice dev server.

## Keys

- `h` `j` `k` `l`: move between recipes, or between the steps and buttons of a recipe
- `gg` `G`: first and last
- `Enter`: open a recipe, or tick a step
- `/`: search. `Enter` goes to the results
- `c`: new recipe
- `e`: change the recipe
- `Esc`: back from a recipe
