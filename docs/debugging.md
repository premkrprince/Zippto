# Debugging notes

## Duplicate orders with different timestamp text

Some repeated order IDs had different raw timestamps and source systems. Comparing the timestamps in IST showed the same order time. The cleaning query standardizes city names and timestamps before comparing order details, and includes status so different events stay distinct. The audit found 3,702 duplicate copies and zero remaining repeated order ID and status groups.

## Workbench audit query lost its connection

The first verification query used separate subqueries for the raw, deduped, test and clean-delivered counts. Workbench returned Error 2013 after about 30 seconds. The retry used one scan of `orders_deduped` to count the deduped rows, test rows and non-test delivered rows with `COUNT` and conditional `SUM` expressions. It finished in about 15 seconds and returned 336,547, 900 and 316,981, respectively. The raw-row count is checked separately in the import script.
