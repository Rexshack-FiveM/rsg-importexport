# rsg-importexport documentation

Version 1.1.1, for FiveM for GTA V Enhanced. Not tested on a live server.

## Overview
| File | What it does |
|---|---|
| `shared/config.lua` | Prices, limits, goods, couriers, vans, log switches |
| `shared/places.lua` | Front desk, yard, docks, rooms, parcel lockers, drop points of the businesses |
| `server/main.lua` | Tables, roles, shared helpers, staff command, exports |
| `server/orders.lua` | Orders, stock, lockers, payments, couriers |
| `server/company.lua` | The page of the owner and the team |
| `server/customers.lua` | Ordering, offering, lockers |
| `server/room.lua` | Going in and out of the warehouse (routing bucket 46001) |
| `server/runs.lua` | Trips with a van |
| `client/` | Door and lockers, page, room with crates, carrying crates |

## Where it comes from
The warehouse rooms, their crate positions, the front desk, the yard, the docks and nine parcel lockers are from the game's special cargo scripts (`am_mp_warehouse`, `gb_contraband_buy`, `gb_contraband_sell`). Three lockers in the north are from the tow truck work. In the game the other side is always an NPC, so orders, offers, prices and lockers are our own.

## How an order goes
| Step | Order of a customer | Offer of a customer | Import | Export |
|---|---|---|---|---|
| Start | The customer pays, the money is held | The goods go in the locker | The safe pays | Goods are chosen from the stock |
| Company | Needs the goods in stock | Accepts it, and the price is held from the safe (or by itself with Automatic) | | |
| Trip | Warehouse to locker or business | Locker to warehouse | Docks to warehouse | Warehouse to docks |
| End | The money goes in the safe | The seller is paid on the bank | The goods are in stock | The docks pay the safe |

- Open orders and offers: 5 for each customer, at most 3 crates each (`Config.Orders`).
- An order nobody could fill is paid back after 24 real hours. An offer that was not accepted goes back into the locker after 24 hours.
- Refunds and payments to somebody who is offline go to their bank account. If the database does not answer, they stay in the table and are tried again.
- When the company is sold or taken back, open orders are paid back and offered goods return to the lockers.
- The company team can also place an order for a business, if they are on the team of that business. The money comes from the safe of the business.

## Trips
A van holds 6 crates, the truck 12. At most 5 jobs on one trip and 4 vans on the road. The server makes the van, keeps the route, counts the crates, and checks the distance to the van and the place, the time between crates and the speed. Imports have to be collected at the docks before they are in stock.
- The driver ends the trip at the warehouse. The wage is for each finished job, from the safe, with 25% more when the van is not damaged. The owner gets no wage.
- Jobs that were not finished wait for a driver again.
- When the van is wrecked, the goods in it are lost for the company. Customers do not lose money: their orders wait again.
- A van is taken back after 60 minutes, or 5 minutes after its driver went offline.

## Couriers
They come when nobody of the company has been online for 5 minutes, or when a job waited 60 minutes (`Config.Courier`). A trip takes 20 minutes and costs $40 plus $20 for each crate. A customer who orders while nobody of the company is online pays this on top, otherwise the company does. With Automatic switched on, offers are accepted at once, and while nobody is online the company also imports what customers ordered.

## Money
| Reason | What |
|---|---|
| `shop:importexport` | Buying the company |
| `service:importexport_upgrade` | Bigger warehouse, truck |
| `refund:importexport` | Half of the price back when it is sold |
| `shop:importexport_goods` | Imports, paid from the safe |
| `service:importexport_courier` | Couriers |
| `transfer:importexport` / `_back` | Orders of customers, and paying them back |
| `transfer:importexport_sale` | Paying a customer for offered goods |
| `transfer:importexport_safe` | Putting money in the safe and taking it out |
| `transfer:importexport_wage` | Wages of drivers |
| `business:importexport` | What the docks pay for exports |
| `business:importexport_lost` | Money that was gone with the company, or could not be paid back |

The docks pay 45% of the import price and customers can never pay less than 100% or sell for more than 90%, so buying and selling again always costs money. When you add goods, keep their import price at least 1.6 times what an NPC pays for them. Income of the company is business income, so it has no line in the automatic balance of rsg-economy.

## Commands
| Command | Who | What |
|---|---|---|
| `/warehouseleave` | Everybody in the warehouse | Brings you outside |
| `/importexport fill` | `rsg.admin` | One crate of everything in stock |
| `/importexport courier` | `rsg.admin` | Couriers do all waiting jobs now |
| `/importexport release` | `rsg.admin` | Takes the company away from its owner, without paying it back |

## Exports
Server: `GetOwner()` (citizen id or nil), `GetRole(src)` (`owner`, `team` or nil), `GetTaken()` and `TakeBack(key, owner)` (for the Properties tab of rsg-admin). Client: `Open()` opens the order page (used by rsg-phone).

Used from other resources: `SupplyInfo`, `SupplyPay`, `SupplyBack` and `SupplyArrive` of rsg-business and rsg-weaponplant.

## Database
`rsg_importexport` (owner, safe, stock and settings), `rsg_importexport_team`, `rsg_importexport_log` (history, 30 days), `rsg_importexport_orders`, `rsg_importexport_lockers`. Created on start (`Config.AutoDatabase`) or with `sql/rsg-importexport.sql`.

## Security
The server decides prices, amounts, distances, roles and routes, and refuses an order when the price on the screen is no longer right. Money is taken before goods move, and every failure is rolled back. Police and ambulance staff on duty cannot buy or work for the company (`Config.BlockedJobs`). Impossible speed and crates carried too fast are reported to rsg-anticheat.

## Item weights
No new items. A crate has no weight: drivers carry it in their hands, not in the inventory.

## To check in game
The three warehouse rooms and the crates in them, the exit and desk spots, the yard, the parcel lockers (a marker only, no prop), the drop points of the bars and the plant, the carrying animation and how the crate is held, and the place behind the van and the truck where crates go in (`back` in `Config.Run.vans`).

## Not included
Nightclubs and rsg-mechanic keep no stock, so there is nothing to supply. Pelts are not traded, because their quality would be lost. Selling is only possible at a parcel locker, not in the phone.

## Discord log
Uses the shared webhook system of rsg-core, channel `importexport`. Set `set rsg_webhook_importexport "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: buying, selling, upgrades and team (`Config.LogOwner`), the safe and imports (`Config.LogMoney`), orders and offers (`Config.LogOrders`), vans sent, finished and wrecked (`Config.LogRuns`) and the staff command (`Config.LogAdmin`).

## Owner on the map (1.1.0)
The icon on the map shows who owns the business: Import and export company (Mia Jones). It changes for everybody online as soon as it is bought, sold or taken back. `Config.BlipOwner` sets how it is written; `false` leaves the owner out. The server sends the name saved with the purchase (`owner_name`). Not tested in game yet.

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
