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
