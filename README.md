# Aside

A native iPhone app for spending on purpose. You see what is free to spend, plan the things you want, and set money aside for them until the day you buy.

**Status:** early. The money rules are written and tested. There are no screens yet.

## How the money works

- **Free balance**: what you can spend today.
- **Set aside**: money that left the free balance for one plan. It is still yours until you buy.
- **Plan**: something you want, with a price, a reason, photos and a day if there is one.
- **Schedule**: income, a bill or a top-up that repeats.

Everything stays on the phone. There is no account and no server.

## Code

`Packages/AsideCore` holds the rules, with no interface code, so its tests also run on Linux:

```bash
swift test --package-path Packages/AsideCore
```

The reasons behind the rules are in [docs/decisions.md](docs/decisions.md).
