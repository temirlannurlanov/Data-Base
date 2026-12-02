-- ============================================================================
-- Laboratory Work №10: SQL Transactions and Isolation Levels
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 3.1 Setup: Create Test Database
-- ----------------------------------------------------------------------------
DROP TABLE IF EXISTS accounts;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS sells;

CREATE TABLE accounts (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    balance DECIMAL(10, 2) DEFAULT 0.00
);

CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    shop VARCHAR(100) NOT NULL,
    product VARCHAR(100) NOT NULL,
    price DECIMAL(10, 2) NOT NULL
);

INSERT INTO accounts (name, balance) VALUES
('Alice', 1000.00),
('Bob', 500.00),
('Wally', 750.00);

INSERT INTO products (shop, product, price) VALUES
('Joe''s Shop', 'Coke', 2.50),
('Joe''s Shop', 'Pepsi', 3.00);


-- ----------------------------------------------------------------------------
-- 3.2 Task 1: Basic Transaction with COMMIT
-- ----------------------------------------------------------------------------
BEGIN;
UPDATE accounts SET balance = balance - 100.00 WHERE name = 'Alice';
UPDATE accounts SET balance = balance + 100.00 WHERE name = 'Bob';
COMMIT;

SELECT * FROM accounts;

/*
Answers to Task 1 Questions:
a) What are the balances of Alice and Bob after the transaction?
   - Alice: 900.00 (1000.00 - 100.00)
   - Bob: 600.00 (500.00 + 100.00)

b) Why is it important to group these two UPDATE statements in a single transaction?
   - To guarantee Atomicity (the 'A' in ACID). Either both operations succeed together or neither takes effect, ensuring money is neither created out of thin air nor lost during a transfer.

c) What would happen if the system crashed between the two UPDATE statements without a transaction?
   - The first UPDATE would already be committed automatically (autocommit mode). Alice's account would be debited by 100.00, while Bob's account would never be credited, resulting in 100.00 disappearing from the system and leaving the database in an inconsistent state.
*/


-- ----------------------------------------------------------------------------
-- 3.3 Task 2: Using ROLLBACK
-- ----------------------------------------------------------------------------
BEGIN;
UPDATE accounts SET balance = balance - 500.00 WHERE name = 'Alice';
SELECT * FROM accounts WHERE name = 'Alice'; -- Shows 400.00 inside this transaction
-- Oops! Wrong amount, let's undo
ROLLBACK;
SELECT * FROM accounts WHERE name = 'Alice'; -- Reverted back to 900.00

/*
Answers to Task 2 Questions:
a) What was Alice's balance after the UPDATE but before ROLLBACK?
   - 400.00 (900.00 - 500.00).

b) What is Alice's balance after ROLLBACK?
   - 900.00 (all uncommitted changes made since BEGIN were undone).

c) In what situations would you use ROLLBACK in a real application?
   - When an error or exception occurs mid-operation (e.g., constraint violation, insufficient funds, network failure).
   - When user input fails business-logic validation after preliminary writes.
   - When a user cancels a multi-step workflow before final confirmation.
*/


-- ----------------------------------------------------------------------------
-- 3.4 Task 3: Working with SAVEPOINTS
-- ----------------------------------------------------------------------------
BEGIN;
UPDATE accounts SET balance = balance - 100.00 WHERE name = 'Alice';
SAVEPOINT my_savepoint;

UPDATE accounts SET balance = balance + 100.00 WHERE name = 'Bob';
-- Oops, should transfer to Wally instead
ROLLBACK TO my_savepoint;

UPDATE accounts SET balance = balance + 100.00 WHERE name = 'Wally';
COMMIT;

SELECT * FROM accounts;

/*
Answers to Task 3 Questions:
a) After COMMIT, what are the balances of Alice, Bob, and Wally?
   - Alice: 800.00 (900.00 - 100.00)
   - Bob: 600.00 (unchanged from Task 1)
   - Wally: 850.00 (750.00 + 100.00)

b) Was Bob's account ever credited? Why or why not in the final state?
   - Temporarily inside the transaction before the ROLLBACK TO my_savepoint command, yes. However, in the final committed state, Bob's account was NOT credited because ROLLBACK TO my_savepoint undid all changes executed after the savepoint was created.

c) What is the advantage of using SAVEPOINT over starting a new transaction?
   - It allows partial rollbacks within a complex transaction without discarding earlier valid work (such as deducting 100.00 from Alice) and without releasing locks or incurring the overhead of starting an entirely new transaction.
*/


-- ----------------------------------------------------------------------------
-- 3.5 Task 4: Isolation Level Demonstration
-- (Requires two concurrent sessions: Terminal 1 and Terminal 2)
-- ----------------------------------------------------------------------------

-- === Scenario A: READ COMMITTED ===
-- [Terminal 1]
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT * FROM products WHERE shop = 'Joe''s Shop'; -- Sees Coke (2.50), Pepsi (3.00)
-- (Wait for Terminal 2 to commit)
SELECT * FROM products WHERE shop = 'Joe''s Shop'; -- Sees Fanta (3.50)
COMMIT;

-- [Terminal 2] (run while Terminal 1 is open)
/*
BEGIN;
DELETE FROM products WHERE shop = 'Joe''s Shop';
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Fanta', 3.50);
COMMIT;
*/

-- === Scenario B: SERIALIZABLE ===
-- Reset data before Scenario B if needed:
-- DELETE FROM products WHERE shop = 'Joe''s Shop';
-- INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Coke', 2.50), ('Joe''s Shop', 'Pepsi', 3.00);

-- [Terminal 1]
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT * FROM products WHERE shop = 'Joe''s Shop'; -- Sees Coke (2.50), Pepsi (3.00)
-- (Wait for Terminal 2 to commit)
SELECT * FROM products WHERE shop = 'Joe''s Shop'; -- Still sees Coke (2.50), Pepsi (3.00)
COMMIT;

-- [Terminal 2] (run while Terminal 1 is open)
/*
BEGIN;
DELETE FROM products WHERE shop = 'Joe''s Shop';
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Fanta', 3.50);
COMMIT;
*/

/*
Answers to Task 4 Questions:
a) In Scenario A, what data does Terminal 1 see before and after Terminal 2 commits?
   - Before Terminal 2 commits: Coke (2.50) and Pepsi (3.00).
   - After Terminal 2 commits: Fanta (3.50). (A non-repeatable read occurred).

b) In Scenario B, what data does Terminal 1 see?
   - Both before and after Terminal 2 commits, Terminal 1 sees the original snapshot: Coke (2.50) and Pepsi (3.00).

c) Explain the difference in behavior between READ COMMITTED and SERIALIZABLE.
   - READ COMMITTED takes a fresh snapshot for each individual statement within the transaction, so it immediately sees rows committed by other transactions between queries.
   - SERIALIZABLE freezes a transaction-wide snapshot from the start (and enforces strict serializability checks), isolating the transaction completely from concurrent modifications until it finishes.
*/


-- ----------------------------------------------------------------------------
-- 3.6 Task 5: Phantom Read Demonstration
-- ----------------------------------------------------------------------------
-- [Terminal 1]
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price), MIN(price) FROM products WHERE shop = 'Joe''s Shop';
-- (Wait for Terminal 2 to commit)
SELECT MAX(price), MIN(price) FROM products WHERE shop = 'Joe''s Shop';
COMMIT;

-- [Terminal 2]
/*
BEGIN;
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Sprite', 4.00);
COMMIT;
*/

/*
Answers to Task 5 Questions:
a) Does Terminal 1 see the new product inserted by Terminal 2?
   - In standard SQL theory, REPEATABLE READ allows phantom reads (so Terminal 1 could see Sprite with MAX = 4.00).
   - Note for PostgreSQL specifically: PostgreSQL's REPEATABLE READ implementation uses Snapshot Isolation (MVCC) and actually prevents phantom reads as well, so in PostgreSQL Terminal 1 will NOT see Sprite until it commits.

b) What is a phantom read?
   - A phantom read occurs when a transaction re-executes a query returning a set of rows that satisfy a search condition and finds that another committed transaction has inserted (or deleted) rows matching that condition in the meantime.

c) Which isolation level prevents phantom reads?
   - SERIALIZABLE (in the SQL standard; in PostgreSQL, both REPEATABLE READ and SERIALIZABLE prevent phantom reads).
*/


-- ----------------------------------------------------------------------------
-- 3.7 Task 6: Dirty Read Demonstration
-- ----------------------------------------------------------------------------
-- [Terminal 1]
BEGIN TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT * FROM products WHERE shop = 'Joe''s Shop';
-- (Wait for Terminal 2 to UPDATE without committing)
SELECT * FROM products WHERE shop = 'Joe''s Shop';
-- (Wait for Terminal 2 to ROLLBACK)
SELECT * FROM products WHERE shop = 'Joe''s Shop';
COMMIT;

-- [Terminal 2]
/*
BEGIN;
UPDATE products SET price = 99.99 WHERE product = 'Fanta';
-- Wait here (don't commit yet)
ROLLBACK;
*/

/*
Answers to Task 6 Questions:
a) Did Terminal 1 see the price of 99.99? Why is this problematic?
   - According to the SQL standard for READ UNCOMMITTED: Yes, it reads 99.99. (Note: PostgreSQL treats READ UNCOMMITTED as READ COMMITTED internally, so PostgreSQL never allows dirty reads).
   - Why it is problematic: Terminal 1 makes decisions or reports based on 99.99, which never actually existed in the committed database state because Terminal 2 rolled back.

b) What is a dirty read?
   - Reading uncommitted data written by another concurrent transaction that has not yet been committed (and may later be rolled back).

c) Why should READ UNCOMMITTED be avoided in most applications?
   - It compromises data integrity and leads to inconsistent calculations, phantom financial figures, and logic bugs based on transient, rolled-back states.
*/


-- ============================================================================
-- 4. Independent Exercises
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Exercise 1: Conditional Transfer ($200 from Bob to Wally) with Error Handling
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_bob_balance DECIMAL(10, 2);
    v_transfer_amount DECIMAL(10, 2) := 200.00;
BEGIN
    -- Lock Bob's row to prevent concurrent race conditions
    SELECT balance INTO v_bob_balance
    FROM accounts
    WHERE name = 'Bob'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Account Bob does not exist.';
    END IF;

    IF v_bob_balance < v_transfer_amount THEN
        RAISE EXCEPTION 'Insufficient funds: Bob has %, required %', v_bob_balance, v_transfer_amount;
    END IF;

    UPDATE accounts
    SET balance = balance - v_transfer_amount
    WHERE name = 'Bob';

    UPDATE accounts
    SET balance = balance + v_transfer_amount
    WHERE name = 'Wally';

    RAISE NOTICE 'Transfer of % from Bob to Wally succeeded.', v_transfer_amount;
EXCEPTION
    WHEN OTHERS THEN
        -- Any unhandled exception in a DO block automatically rolls back the subtransaction
        RAISE NOTICE 'Transaction failed and rolled back: %', SQLERRM;
END $$;

SELECT * FROM accounts;


-- ----------------------------------------------------------------------------
-- Exercise 2: Multiple Savepoints Workflow
-- ----------------------------------------------------------------------------
BEGIN;

-- 1. Inserts a new product
INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Mountain Dew', 3.25);

-- 2. Creates a savepoint
SAVEPOINT sp_after_insert;

-- 3. Updates the price
UPDATE products
SET price = 3.75
WHERE shop = 'Joe''s Shop' AND product = 'Mountain Dew';

-- 4. Creates another savepoint
SAVEPOINT sp_after_update;

-- 5. Deletes the product
DELETE FROM products
WHERE shop = 'Joe''s Shop' AND product = 'Mountain Dew';

-- 6. Rolls back to the first savepoint
ROLLBACK TO SAVEPOINT sp_after_insert;

-- 7. Commits
COMMIT;

SELECT * FROM products;

/*
Final State Documentation (Exercise 2):
- Rolling back to `sp_after_insert` undid both the DELETE and the price UPDATE (as well as invalidating `sp_after_update`).
- Therefore, the newly inserted product ('Joe''s Shop', 'Mountain Dew', 3.25) remains in the `products` table with its original inserted price of 3.25, alongside all previously existing products.
*/


-- ----------------------------------------------------------------------------
-- Exercise 3: Concurrent Banking Withdrawal Scenario
-- ----------------------------------------------------------------------------
-- Setup a joint account with 500.00
INSERT INTO accounts (name, balance) VALUES ('JointAccount', 500.00);

/*
Scenario: User A and User B both try to withdraw 400.00 simultaneously from JointAccount (balance = 500.00).

1) Under READ COMMITTED (without row locking):
   - Session 1: BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
   - Session 1: SELECT balance FROM accounts WHERE name = 'JointAccount'; -- reads 500.00
   - Session 2: BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
   - Session 2: SELECT balance FROM accounts WHERE name = 'JointAccount'; -- reads 500.00
   - Both see sufficient funds (500 >= 400) and execute:
     UPDATE accounts SET balance = balance - 400.00 WHERE name = 'JointAccount';
   - Session 1: COMMIT; (balance becomes 100.00)
   - Session 2: COMMIT; (balance becomes -300.00 -> Overdraft / Lost update anomaly!)

2) Under SERIALIZABLE (or REPEATABLE READ in PostgreSQL):
   - Session 1: BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
   - Session 2: BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
   - Session 1: SELECT balance FROM accounts WHERE name = 'JointAccount'; -- reads 500.00
   - Session 2: SELECT balance FROM accounts WHERE name = 'JointAccount'; -- reads 500.00
   - Session 1: UPDATE accounts SET balance = balance - 400.00 WHERE name = 'JointAccount';
   - Session 2: UPDATE accounts SET balance = balance - 400.00 WHERE name = 'JointAccount'; -- blocks waiting for Session 1
   - Session 1: COMMIT; -- succeeds, balance is 100.00
   - Session 2: Immediately fails with:
     ERROR: could not serialize access due to concurrent update
   - Session 2 must ROLLBACK and retry, preventing the overdraft.
*/


-- ----------------------------------------------------------------------------
-- Exercise 4: Sells(shop, product, price) — MAX < MIN Anomaly & Fix
-- ----------------------------------------------------------------------------
CREATE TABLE sells (
    shop VARCHAR(100),
    product VARCHAR(100),
    price DECIMAL(10, 2)
);

INSERT INTO sells (shop, product, price) VALUES
('Joe''s Shop', 'Coke', 2.50),
('Joe''s Shop', 'Pepsi', 3.00);

/*
Part A: Demonstrating MAX < MIN without proper transaction isolation
- Suppose Sally runs two separate auto-committed SELECT statements (no enclosing transaction) while Joe updates prices without a transaction:

  1. Sally runs Query 1:
     SELECT MAX(price) FROM sells WHERE shop = 'Joe''s Shop';
     -- Result: 3.00 (Pepsi)

  2. Concurrently, Joe updates Pepsi to 1.50 and Coke to 2.00 (auto-committed separately):
     UPDATE sells SET price = 1.50 WHERE shop = 'Joe''s Shop' AND product = 'Pepsi';
     UPDATE sells SET price = 2.00 WHERE shop = 'Joe''s Shop' AND product = 'Coke';

  3. Sally runs Query 2:
     SELECT MIN(price) FROM sells WHERE shop = 'Joe''s Shop';
     -- Result: 1.50 (or if Joe raised prices to 4.00 and 5.00, Sally gets MAX = 3.00 and MIN = 4.00 -> MAX < MIN!)

  Specifically, for MAX < MIN:
  1. Sally: SELECT MAX(price) FROM sells WHERE shop = 'Joe''s Shop'; -> returns 3.00
  2. Joe:   UPDATE sells SET price = 5.00 WHERE shop = 'Joe''s Shop' AND product = 'Coke';
  3. Joe:   UPDATE sells SET price = 4.00 WHERE shop = 'Joe''s Shop' AND product = 'Pepsi';
  4. Sally: SELECT MIN(price) FROM sells WHERE shop = 'Joe''s Shop'; -> returns 4.00
  Result: Sally observed MAX = 3.00 and MIN = 4.00 (MAX < MIN).

Part B: Fixing the issue with proper transactions
- Joe wraps his price updates in a single atomic transaction, and Sally wraps her reads in a REPEATABLE READ (or SERIALIZABLE) transaction:
*/

-- Joe's atomic update transaction:
BEGIN;
UPDATE sells SET price = 5.00 WHERE shop = 'Joe''s Shop' AND product = 'Coke';
UPDATE sells SET price = 4.00 WHERE shop = 'Joe''s Shop' AND product = 'Pepsi';
COMMIT;

-- Sally's consistent read transaction:
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price) AS max_price FROM sells WHERE shop = 'Joe''s Shop';
SELECT MIN(price) AS min_price FROM sells WHERE shop = 'Joe''s Shop';
COMMIT;


-- ============================================================================
-- 5. Questions for Self-Assessment (Written Answers)
-- ============================================================================
/*
1. Explain each ACID property with a practical example.
   - Atomicity: All operations in a transaction succeed or all fail. Example: Transferring $100 from Account A to Account B must both debit A and credit B; if crediting B fails, debiting A is rolled back.
   - Consistency: A transaction brings the database from one valid state to another, respecting all constraints (PRIMARY KEY, CHECK, FOREIGN KEY). Example: A CHECK (balance >= 0) constraint prevents a withdrawal that would leave a negative balance.
   - Isolation: Concurrent transactions execute as if they were run sequentially without interfering with each other. Example: Two customers booking the last concert ticket simultaneously will not both succeed.
   - Durability: Once a transaction is committed, its changes survive power loss or system crashes via write-ahead logs (WAL). Example: After receiving an order confirmation, a server reboot will not erase the order.

2. What is the difference between COMMIT and ROLLBACK?
   - COMMIT permanently saves all changes made during the current transaction and makes them visible to other sessions.
   - ROLLBACK cancels the current transaction, undoing all changes made since BEGIN and restoring the database to its prior state.

3. When would you use a SAVEPOINT instead of a full ROLLBACK?
   - When a long or multi-step transaction encounters a localized error or optional step failure, and you want to undo only the recent statements back to a specific checkpoint while keeping earlier work intact.

4. Compare and contrast the four SQL isolation levels.
   - READ UNCOMMITTED: Lowest isolation, highest concurrency; allows dirty reads, non-repeatable reads, and phantom reads.
   - READ COMMITTED: Prevents dirty reads by reading only committed data per statement; allows non-repeatable reads and phantom reads.
   - REPEATABLE READ: Prevents dirty reads and non-repeatable reads by keeping row values consistent across reads; allows phantom reads in the SQL standard (prevented in PostgreSQL).
   - SERIALIZABLE: Highest isolation, lowest concurrency; prevents all read phenomena by ensuring transactions behave as if executed serially.

5. What is a dirty read and which isolation level allows it?
   - A dirty read occurs when a transaction reads uncommitted changes made by another active transaction. Only READ UNCOMMITTED allows it (in standard SQL).

6. What is a non-repeatable read? Give an example scenario.
   - A non-repeatable read happens when a transaction reads the same row twice and gets different values because another transaction modified and committed that row in between. Example: Transaction 1 reads a product price as $10; Transaction 2 updates it to $12 and commits; Transaction 1 re-reads the price and sees $12.

7. What is a phantom read? Which isolation levels prevent it?
   - A phantom read happens when a transaction re-runs a query with a WHERE condition and sees new or deleted rows inserted/removed by another committed transaction. SERIALIZABLE prevents it in standard SQL (and both REPEATABLE READ and SERIALIZABLE prevent it in PostgreSQL).

8. Why might you choose READ COMMITTED over SERIALIZABLE in a high-traffic application?
   - SERIALIZABLE introduces locking/serialization overhead and causes transaction serialization failures that require application retry loops, reducing throughput. READ COMMITTED offers much higher concurrency and lower latency when strict serializability is unnecessary.

9. Explain how transactions help maintain database consistency during concurrent access.
   - Transactions group dependent operations into atomic units and use concurrency control mechanisms (locks and Multi-Version Concurrency Control / MVCC snapshots) to prevent race conditions, partial updates, lost updates, and dirty reads.

10. What happens to uncommitted changes if the database system crashes?
    - Upon restart, the database recovery manager uses the transaction log (WAL) to roll back all incomplete/uncommitted transactions, ensuring only committed data remains on disk.
*/
