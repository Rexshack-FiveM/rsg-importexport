# rsg-importexport

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

One player owns the import and export company of the server. Everybody can order goods they are short of and sell what they have too much of, and every order is a real job for a driver with a van. When nobody of the company is online, couriers (not players) do the deliveries, more slowly and for a fee.

- **The company** costs $250,000. The front desk is at Logistics Depot in Cypress Flats (1019.1, -2511.7). Inside is the game's own cargo warehouse in three sizes, so no map has to be added. The stock is visible as crates.
- **Ordering:** in the Goods app of rsg-phone or at the front desk. The customer pays at once, but the company only gets the money when the goods arrive. What cannot be delivered within 24 hours is paid back.
- **Selling:** bring goods to a parcel locker. The company accepts at its own price, and the seller is paid when a driver has collected them. Offers that are not accepted within 24 hours go back into the locker.
- **Delivering:** drivers choose up to 5 jobs, load the crates by hand, drive, and carry them to the customer. A customer who stands at the locker gets the goods in hand, otherwise they wait in the locker, where only that customer can take them.
- **Imports and exports:** goods can be bought at the docks (Pier 400) and the rest sold there for 45% of the import price, at most $10,000 a day. Both have to be driven.
- **Businesses:** the owned bars (rsg-business) and the weapons plant (rsg-weaponplant) can order supplies from their own safe. They go straight into their store.
- **Couriers** take over 5 minutes after the last one of the company went offline, or when a job waited 60 minutes. A trip takes 20 minutes and costs $40 plus $20 for each crate.
- **The owner** sets prices and wages, hires up to 8 drivers, and can buy a bigger warehouse and a truck.

No weapons, drugs or stolen goods are traded. While nobody owns the company, nothing can be ordered or sold.

## Goods
| Goods | In a crate | Import price for one |
|---|---|---|
| Water, bread | 20 | $3 |
| Bandage | 20 | $16 |
| Cloth | 50 | $8 |
| Scrap metal | 40 | $6 |
| Phone | 5 | $200 |
| Elk call | 10 | $45 |
| Copper wire | 30 | $14 |
| Old electronics | 15 | $38 |
| Venison | 20 | $14 |
| Boar meat, mountain lion meat | 20 | $12 |
| Bar supplies for Tequi-la-la | 10 | $17 |
| Bar supplies for Vanilla Unicorn | 10 | $29 |
| Metal for the weapons plant | 25 | $28 |
| Powder for the weapons plant | 30 | $7 |

Customers pay 130% of the import price (the owner can set 100% to 200%), and the company buys at 60% (20% to 90%). Prices are before rsg-economy's multipliers. Change the list in `Config.Goods`.

## Install
1. Requires rsg-core 2.19.1, rsg-inventory and oxmysql. rsg-phone 1.13.0 (Goods app), rsg-business 1.5.0, rsg-weaponplant 1.1.0, rsg-admin 1.13.0, rsg-economy, rsg-reputation 1.2.23, rsg-target, rsg-fuel and rsg-anticheat are used when they run.
2. Add `ensure rsg-importexport` to server.cfg after rsg-inventory, rsg-business and rsg-weaponplant.
3. The tables are created by themselves. By hand: `sql/rsg-importexport.sql`.

Settings: `shared/config.lua`, places: `shared/places.lua`. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro). Item names come from rsg-inventory.

To try it (permission `rsg.admin`): buy the company, then `/importexport fill` fills the warehouse, `/importexport courier` lets the couriers work at once, and `/importexport release` takes the company away from its owner. `/warehouseleave` brings you outside when the door does not work.

See DOCS.md for details.

## Discord log
Channel `importexport`: `set rsg_webhook_importexport "https://discord.com/api/webhooks/..."` in server.cfg, or the default `rsg_webhook`. See DOCS.md for what is logged.

## 1.1.0: the owner on the map
The icon on the map shows who owns the business: Import and export company (Mia Jones). It changes for everybody online as soon as it is bought, sold or taken back. `Config.BlipOwner` sets how it is written; `false` leaves the owner out.

## 1.1.1: fixes
- The price of an order is paid back to the right character when the order could not be saved and the customer left meanwhile.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## 1.0.1: fixes
- When a character is deleted, what they ordered for a business still arrives (before, the money of the business was lost), and goods of their own order that were already on the road go back into the stock.
- The daily limits stay counted when the company is sold or taken back.
- Everybody's map is updated when the company loses its owner.

## 1.0.2: fixes
- The money of a sale or a refund is no longer lost when the owner leaves the server at that moment. Needs rsg-core 2.24.0.
- Unused code is gone. Nothing works differently.

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
