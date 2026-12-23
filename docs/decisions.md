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
- **The interface has no accent colour.** The photos bring the colour.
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
