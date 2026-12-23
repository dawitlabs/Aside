# Aside

A native iPhone app for spending on purpose. You see what is free to spend, plan the things you want, and set money aside for them until the day you buy.

**Status:** early. The money rules are tested. The main screens have been checked on an iPhone. The bank message screens have not.

## How the money works

- **Free balance**: what you can spend today.
- **Set aside**: money that left the free balance for one plan. It is still yours until you buy.
- **Plan**: something you want, with a price, a reason, photos and a day if there is one.
- **Schedule**: income, a bill or a top-up that repeats.

- **Salary**: a monthly amount on a day you choose.
- **Left today**: what can be spent each day until the salary, after bills, planned savings and debts.
- **Loan**: money lent or borrowed, until it is paid back.
- **Limit**: the most to spend on one category in a month.
- **Bank messages**: what Ethiopian banks and wallets text you, logged without asking, and your balance along with it. Apple’s Shortcuts app passes them on. A second shortcut brings in the old ones.
- **Currency**: birr to start with, and any other. An expense or price can be typed in another currency and is converted at the day's rate.

Your money and photos stay on the phone. There is no account. The app goes online only to download exchange rates, and never sends an amount.

## Code

`Packages/AsideCore` holds the rules, with no interface code, so its tests also run on Linux:

```bash
swift test --package-path Packages/AsideCore
```

`Sources/Aside` is the SwiftUI app. It builds on Linux with [xtool](https://github.com/xtool-org/xtool):

```bash
xtool dev build -c release
```

The reasons behind the rules are in [docs/decisions.md](docs/decisions.md).
