# NOTES — BidNile

## 1. Schemas

| Schema | Tables | Why |
|---|---|---|
| **Membership** | City, Member, Wallet | People, where they live, and their money: everything about "who". |
| **Logistics** | Warehouse, Employee | Physical places and the staff who run them. |
| **Catalog** | Category, Item, ItemPhoto | What is for sale and how it is described. |
| **Sales** | Auction, Bid, AuctionFollower | The auction process itself. |


## 2. Relationship types

| Type | Where in BidNile | How I mapped it |
|---|---|---|
| 1:1 | Member – Wallet (also Member – Employee) | The child's PK is also an FK to Member (`Wallet.MemberId`), so a member can't have two wallets and a wallet can't be shared. |
| 1:N | City→Member, City→Warehouse, Category→Item, Item→Auction, Auction→Bid, Warehouse→Employee | FK on the "many" side. |
| M:N | Member ↔ Auction via **Bid**; Member ↔ Auction via **AuctionFollower** | A link table. Bid has its own `BidId` PK because the same member can bid many times on one auction; AuctionFollower uses the composite PK (AuctionId, MemberId) so nobody follows twice. |
| Recursive | Member invited by Member; Category parent/child | FK to the same table (`InvitedById`, `ParentCategoryId`), nullable for the first member / top-level categories. |
| Circular | Warehouse ↔ Employee | `Employee.WarehouseId` → Warehouse (works there) and `Warehouse.ManagerId` → Employee (manages it). `ManagerId` is nullable, with a filtered unique index so a person manages at most one warehouse. |
| Weak entity | ItemPhoto | Identified by its item and position: composite PK (ItemId, Position); FK uses `ON DELETE CASCADE`. |

## 3. Data-type choices

- GUID for members ecaue the phone app created the id before the server sees the request so it can't e a runnig number that database handsout, also for security reasons.. 
so the the id would'nt not be predected in the frontend
- BIGINT for bids because there would be hundred of millions of bid a year and
  that would overflow or pass the int limit withing few years
- FOAT for GPS because GPS values are just approximate measurements with many
  decimals.. and DEcimal for money because it must be excat and because the
  wal#t must never drift bby fraction of a cent.
- DATETIMEOFFSET for auctions becaue memers are in cairo or ridadth etc. the
  auction must rememerr the offset it was created.. and DATETIME2 throws it
  away.

## 4. Why can't the circular relationship be created inside CREATE TABLE?

a foreign key can only point to one table that already exists. 

## 5. Order I filled the tables

City → Member → Wallet → Warehouse (no manager) → Employee → *(set managers in Edit Top 200 Rows)* → Category → Item → ItemPhoto → Auction → Bid → AuctionFollower.

FKs are already on, so a row can only be loaded when every row it points to exists. The circle is broken by loading warehouses with an empty `ManagerId`, then employees, then filling the managers. Inside Member and Category the rows are sorted so inviters / parent categories come first (the recursive FKs).

## 6. The errors in 3.6 and 3.11

**3.6** —  `ALTER TABLE Logistics.Warehouse ALTER COLUMN MaxItems SMALLINT NOT NULL;`
`Msg 5074: The object 'CK_Warehouse_MaxItems' is dependent on column 'MaxItems'.` / `Msg 4922: ALTER TABLE ALTER COLUMN MaxItems failed because one or more objects access this column.`
*Cause:* the '>0' CHECK is attached to that column and fix was to drop the check and
change the type to smallint

**3.11** — `ALTER TABLE Membership.Member DROP COLUMN IsVerified;`
`Msg 5074: The object 'DF_Member_IsVerified' is dependent on column 'IsVerified'.` / `Msg 4922: ALTER TABLE DROP COLUMN IsVerified failed because one or more objects access this column.`
*Cause:* the DDEFUALT contraint lives on that column, and fix was 'DROP CONTRAINT DF_MEMEBER_IsVerified' first, then drop the column 


## 7. Hand trace of Task 5 — `nums = [1, 2, 3, 4]`

| i | nums[i] | prefix[i] (product left of i) | suffix[i] (product right of i) | answer = prefix × suffix |
|---|---|---|---|---|
| 0 | 1 | 1 | 2·3·4 = 24 | 24 |
| 1 | 2 | 1 | 3·4 = 12 | 12 |
| 2 | 3 | 1·2 = 2 | 4 | 8 |
| 3 | 4 | 1·2·3 = 6 | 1 | 6 |

Built as `prefix = [1, 1, 2, 6]`, `suffix = [24, 12, 4, 1]`, answer `[24, 12, 8, 6]`.

**O(1)-space version:** pass 1 left→right stores prefix in `answer`: `[1, 1, 2, 6]`. Pass 2 right→left with a running `right` (starts 1): i=3: 6·1 = 6, right=4 · i=2: 2·4 = 8, right=12 · i=1: 1·12 = 12, right=24 · i=0: 1·24 = 24. Result `[24, 12, 8, 6]`.
