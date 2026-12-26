# Debugging notes

## Duplicate orders with different timestamp text

Some repeated order IDs had different raw timestamps and source systems. Comparing the timestamps in IST showed the same order time. The cleaning query standardizes city names and timestamps before comparing order details, and includes status so different events stay distinct. The audit found 3,702 duplicate copies and zero remaining repeated order ID and status groups.

## Workbench audit query lost its connection

The first verification query used separate subqueries for the raw, deduped, test and clean-delivered counts. Workbench returned Error 2013 after about 30 seconds. The retry used one scan of `orders_deduped` to count the deduped rows, test rows and non-test delivered rows with `COUNT` and conditional `SUM` expressions. It finished in about 15 seconds and returned 336,547, 900 and 316,981, respectively. The raw-row count is checked separately in the import script.

## Delivery minutes are decimal-formatted text

The independent CSV check first tried to parse `delivered_minutes` directly as an integer and failed on `9.0`. Parsing the string as a decimal resolved the error. The SQL uses `DECIMAL` for both delivered and promised minutes before applying `delivered_minutes <= promised_minutes`.

## Refund IDs do not match delivered order IDs

The brief describes refunds linked by `order_id`. The MySQL audit found 10,005 unique non-test refund IDs, with zero matching non-test delivered IDs across the 16 weeks. The CSV check agreed. Q2 and Q9 therefore aggregate refund amounts using each refund row's normalized city and recorded IST timestamp. The Q9 numerator is the refund GMV recorded in that time band. Original delivery time bands cannot be recovered by joining these IDs.

## MySQL could not reopen the experiment temporary table

Workbench returned Error 1137 when the experiment contrast query joined a summary to itself. Both branches traced back to the same session temporary table. The contrast now uses a window function to add the control estimate and variance to each metric group before selecting the free-delivery row. The weekly comparison uses the same method, partitioned by launch week.
