-- Monthly budget. Grain: month + account + cost center.
CREATE TABLE dwh.fct_budget
(
    month_key        INT            NOT NULL,  -- date_key of the first day of the month
    account_key      INT            NOT NULL,
    cost_center_key  INT            NOT NULL,
    amount_huf       DECIMAL(19, 2) NOT NULL,
    load_batch_id    INT            NOT NULL,
    CONSTRAINT pk_fct_budget PRIMARY KEY CLUSTERED (month_key, account_key, cost_center_key),
    CONSTRAINT fk_fct_budget_month FOREIGN KEY (month_key) REFERENCES dwh.dim_date (date_key),
    CONSTRAINT fk_fct_budget_account FOREIGN KEY (account_key) REFERENCES dwh.dim_account (account_key),
    CONSTRAINT fk_fct_budget_cost_center
        FOREIGN KEY (cost_center_key) REFERENCES dwh.dim_cost_center (cost_center_key)
);
