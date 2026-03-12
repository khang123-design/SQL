-- Cohort retention
with table_first as
(
    SELECT customer_ID, order_id, transaction_date, Min(Month(transaction_date)) OVER(partition by customer_ID) as first_month
    from payment_history_17 as his_17
    left join product as pro
    on pro.product_number=his_17.product_id
    where sub_category= 'Electricity'
    and message_id=1
)
, table_month AS
(
    select *,MONTH(transaction_date)- first_month as month_n
    from table_first
)
, table_retained as
(
    select first_month, month_n, COUNT(distinct customer_ID) as retained_customer
    from table_month
    GROUP by first_month, month_n
)
select *,original_customer=MAx(retained_customer) OVER(partition by first_month)
    ,original_customer_1= FIRST_VALUE(retained_customer) OVER(partition by first_month order by month_n)
    , cast(retained_customer as decimal)/MAx(retained_customer) OVER() as pct
into #table_retaintion
from table_retained
--> Đã lưu kết quả 78 dòng vào bảng local: #table_retaintion

SELECT * from #table_retaintion


select first_month,original_customer
       ,"0","1","2","3","4","5","6","7","8","9","10","11"
from (
    SELECT first_month,original_customer,month_n,pct
    from #table_retaintion
) as source_table
PIVOT
(
    sum(pct)
    for month_n in ("0","1","2","3","4","5","6","7","8","9","10","11")
) as pivot_logic
order by first_month
