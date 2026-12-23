# Decisions

- **Balances are never stored.** They are added up from the list of moves, so a balance cannot disagree with its history.
- **Money is a whole number of the smallest unit** (cents), never a decimal. Yen has no smaller unit and dinars have three places.
- **Setting money aside is not spending.** Spending totals count expenses and purchases only.
- **A plan can never take more than is free.** A logged expense can push the balance below zero, because that money is already gone and hiding it would be wrong.
- **A scheduled top-up moves in full or not at all.** If the balance is too low, nothing moves and the app says so.
- **On a shared day** income runs first, then bills, then top-ups.
- **Every move has a reason.** Moves for a plan use the plan's reason unless another one is typed.
- **Buying uses the money set aside first**, then the free balance. Anything left over goes back.
- **Only income and expenses can be edited or deleted.** Plan moves are undone by putting money back.
- **Notifications are local.** The app plays the schedules forward to know each amount, and plans them again after every change.
- **A save is refused until a load has worked**, so a failed read can never replace a real book with an empty one.

## Look and feel

- **Direction A, "Colour", was picked on 23 December 2026** from three working prototypes. A thing starts grey and gets its colour as money is set aside, so there are no progress bars.
- **Home is version B, "Line"**, picked on 23 December 2026 from three prototypes: the balance, this month as one line against the last one, the things as cards, then the latest entries. It replaced one big thing at a time.
- **Four tabs and a plus.** A tab stays loaded once it was opened, so it keeps its scroll position. Outside birr there is no Bank tab.
- **A card takes its colour from the photo**, pale in light mode and deep in dark mode. A thing without a photo gets a symbol guessed from its name, and a colour that stays the same for that name.
- **Graphs are "Bubbles", Bank is "Cards" and More is "Tiles"**, picked on 23 December 2026 from two moving prototypes for each tab. The balance and the months in and out stay below the bubbles.
- **A category and a bank have their own colour**, the same everywhere. It never stands alone: a symbol or a name is always with it. The rarest categories share grey, because more colours than eight are hard to tell apart.
- **Buttons, lines and text have no accent colour.**
- **Dragging up on a thing sets money aside.** Every drag also has a typed version, and VoiceOver can do it by swiping up and down.
- **Photos lose their background on the phone** with Apple's Vision framework. A photo with no clear object is shown whole. Saved copies leave out the place and time stored in the original.
- **Notification permission is asked for the first time money moves**, when the reason is obvious.
- **Host Grotesk is bundled** under the SIL Open Font License, cut into three weights and renamed.

## Currencies and salary

- **Birr is the default for everyone**, whatever region the iPhone is set to. It is written `Br`, because most regions would print `ETB`.
- **The book has one currency.** Something typed in another currency is converted once, and the original amount is kept on the entry. Later rate changes never move an old balance.
- **Changing the book's currency keeps the numbers** and asks first. It does not convert them.
- **Rates come from open.er-api.com**: free, no key, 166 currencies including birr, updated daily. Its terms require the credit link next to converted amounts. They are saved on the phone, so converting also works offline.
- **A salary is counted from January**, so one on the 31st returns to the 31st after a short month. It never pays out on the day it is set, because that money may already be in the balance.

## Daily amount, loans, limits and backups

- **The daily amount only counts money that is already there.** Income expected before payday is left out, so the number is safe to spend.
- **Spending today comes off today's share.** It does not lower every other day until tomorrow.
- **The payday split uses at most half** of what is left after bills. Plans with the nearest day come first. Nothing moves until it is approved.
- **Loans are not spending.** They stay out of the month's total and the limits. Lent money leaves the balance until it comes back.
- **Borrowed money never changes the balance**, when it comes or when it goes back, because it is not the owner's. If it goes through the bank, the balance still follows the bank.
- **A limit warns twice at most**: at four fifths, and when it is passed. It never blocks an entry.
- **"Still want it?" is asked after a week, then every 30 days**, and not when the buying day is tomorrow or closer.
- **Receipts are read on the phone** with Apple's Vision framework. If there is no line with a total, the app says so and does not guess.
- **The lock covers the app in its own window**, because sheets sit above the main screen. It accepts the passcode too. A phone without a passcode stays open, or its owner would be locked out for good. Notifications still show amounts.
- **A backup is one file that is not encrypted**, and the app says so. Photo names inside it are checked before anything is written.
- **Saves are version 3.** An older app refuses them instead of dropping what it does not know. Opening a version 2 save takes borrowed money out of the balance.

## Bank messages

- **iPhone apps can't read messages**, so a Shortcuts automation writes each one to `Bank messages/messages.txt` in Aside's own folder in Files. That is the only folder other apps can see. The money itself is stored somewhere private.
- **A file and not a Shortcuts action**, because App Intents need a metadata tool from Xcode that was not found for Linux.
- **The shortcut is shared with an iCloud link**, which the setup screen opens. It does not ask for the folder, because on iOS 27.0 the Add Shortcut button does nothing when a shortcut asks for one. The link remembers the folder instead, and the setup screen says to check it. On iOS 27 it also brings its two message triggers, ETB and ብር. Older versions of iOS drop them, so people there make the automation themselves. A change to the shortcut needs a new link.
- **Every message is logged without asking.** This was asked for on 23 December 2026. A message needs a balance or a reference to count, so adverts, codes and failed payments are left out.
- **Nothing is counted twice.** A repeated message, an entry typed by hand for the same amount within a day, and the scheduled salary are all recognised.
- **Money moved between your own accounts cancels out**, if one message names the other account. Only the fee stays.
- **In birr the balance is what the banks say, and nobody types it.** This was asked for on 23 December 2026. Each message that changes something makes the free balance the banks' total without the money that is set aside. An entry typed by hand counts until the next message, so cash is not tracked for long. Other currencies have no bank messages, so there the balance is still typed.
- **Old messages come in through a second shortcut**, which finds them with Find Message (iOS 26 and later) and writes `history.txt`. They fill in the past. The first balance is worked out backwards, so that everything since leads to the newest balance.
- **An import says what it left out.** Messages with an amount that were not logged are shown after a sync and never saved. When Aside learns a new wording, `BankReader.version` goes up and the next sync reads every message again.
- **Sync runs the old-messages shortcut again** through `shortcuts://x-callback-url`, and Shortcuts opens Aside when it is done. It looks through every bank message each time. The ones Aside has read are skipped. The shortcut is found by its name, so renaming it breaks the button.
- **A fake message can be logged.** The text does not prove who sent it, and the setup screen says so.
- **The wording comes from public samples** for CBE, telebirr, Awash, Dashen and Abyssinia. Other banks use the same general rules and have not been checked against real messages.
