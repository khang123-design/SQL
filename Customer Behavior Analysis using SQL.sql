-- Bài 1: Trong bảng 2018 hãy tính ra tỷ lệ giữa khách hàng chuyển đổi (khách hàng từ khuyến mãi sang normal)/KH có đơn hàng dầu tiên là khuyến mãi
-- Để tính được sl khách hàng chuyển đổi  gán nhẫn normal promotion nếu hiện tại normal và trước đó nó là promotion thì count 
-- nhưng phải join với bảng có Khách hàng có đon hàng đầu tiên là promotion 
with table_join as
(
    select customer_Id, order_id,promotion_id,transaction_date
       , case when promotion_id <> '0' then 'promotion' else 'normal' end as  [type] 
       , row_number() over(PARTITION by customer_ID order by transaction_date asc) as rn
       , lag(case when promotion_id <> '0' then 'promotion' else 'normal' end,1) over (partition by customer_ID order by transaction_date) as previous_type
    from payment_history_18 as his_18
    join product as pro
    on pro.product_number=his_18.product_id
    where message_id=1
        and sub_category='Electricity'
)
, list_cus_promo as
(
    select customer_ID
    from table_join
    where [type]='promotion' and rn=1
)
select count(distinct table_join.customer_ID) as converted_customers
      ,(SELECT count (customer_ID) from list_cus_promo) as total_pro_customer
      ,cast (count(distinct table_join.customer_ID) as DECIMAL)/(SELECT count (customer_ID) from list_cus_promo) as pct
from table_join
join list_cus_promo 
on table_join.customer_ID=list_cus_promo.customer_ID
where [type]='normal' and previous_type='promotion'
-- Bài 2: trong bảng 2017 lấy đơn hàng thành công và sub_category= 'Electricity', sau đó tính cohort của tháng 1
with table_first as 
(
    SELECT customer_ID,order_id,transaction_date
        , Min(Month(transaction_date)) OVER(partition by customer_Id) as first_month
    from payment_history_17 as his_17
    left join product as pro
    on his_17.product_id=pro.product_number
    where message_id=1
    and sub_category= 'Electricity'
)
, table_month as
(
    SELECT *, Month(transaction_date)- first_month as month_n
    from table_first
) 
, table_retaineds as
(
    SELECT month_n,first_month, COUNT(distinct customer_ID) as retained_customers
    from table_month
    where first_month=1
    GROUP by month_n,first_month
)
SELECT *, original_customer=MAX(retained_customers) OVER()
        , cast(retained_customers as decimal) /MAX(retained_customers) OVER() as pct
from table_retaineds

-- tương tự như bài trên nhưng làm cho 12 tháng
with table_first as 
(
    SELECT customer_ID,order_id,transaction_date
        , Min(Month(transaction_date)) OVER(partition by customer_Id) as first_month
    from payment_history_17 as his_17
    left join product as pro
    on his_17.product_id=pro.product_number
    where message_id=1
    and sub_category= 'Electricity'
)
, table_month as
(
    SELECT *, Month(transaction_date)- first_month as month_n
    from table_first
) 
, table_retaineds as
(
    SELECT first_month,month_n, COUNT(distinct customer_ID) as retained_customers
    from table_month
    GROUP by month_n,first_month
)
, table_rentention as
(
    SELECT *, original_customer=MAX(retained_customers) OVER( partition by first_month)
        , FIRST_VALUE(retained_customers) OVER (partition by first_month order by month_n) original_customer_2
        , cast(retained_customers as decimal) /MAX(retained_customers) OVER() as pct
    from table_retaineds
)
select first_month,original_customer
       ,"0","1","2","3","4","5","6","7","8","9","10","11"
from (
    select first_month, month_n,original_customer,cast(pct as decimal(10,2)) as pct
    from table_rentention
) as source_table  
PIVOT
(
    sum(pct)
    for month_n in ("0","1","2","3","4","5","6","7","8","9","10","11")
) as pivot_logic
order by first_month
-- Bài 3: Tính RFM của từng khách hàng và gôm thành các segments và sub_category='Electricity'
-- B1: tính rfm cho từng khách hàng
with table_rfm as
(
    select customer_Id
       ,recently=DATEDIFF(Day,Max(transaction_date),'2018-12-31')
       ,frequently=count(order_ID)
       ,monetary=sum(cast(final_price as Bigint))
    from (select * from payment_history_17 union select * from payment_history_18) as his
    left join product as pro
    on pro.product_number=his.product_id
    where message_id=1
        and sub_category='Electricity'
    group by customer_Id
)
-- B2: vị trí theoe percentile
, table_rank as
(
    SELECT *
      ,PERCENT_rank() OVER(order by recently asc) as r_rank
      ,PERCENT_rank() OVER(order by frequently desc) as f_rank
      ,PERCENT_rank() OVER(order by monetary desc) as m_rank
    from table_rfm
)
-- B3: Nhóm thành 4 tiers cho mỗi chỉ số
, table_tier AS
(
    select *
        , case when r_rank <=0.25 then 1
               when r_rank <=0.5 then 2
               when r_rank <=0.75 then 3
               ELSE 4 end as  r_tier
        , case when f_rank <=0.25 then 1
               when f_rank <=0.5 then 2
               when f_rank <=0.75 then 3
               ELSE 4 end as  f_tier
        , case when m_rank <=0.25 then 1
               when m_rank <=0.5 then 2
               when m_rank <=0.75 then 3
               ELSE 4 end as  m_tier
    FROM tABLE_RANk
)
, table_score AS
(
    SELECT *, concat(r_tier,f_tier,m_tier) as rfm_score
    from table_tier
)
,table_segment as
(
    SELECT *
      ,case 
        when rfm_score=111 then 'Best customer' -- Khách hàng tốt nhất 
        when rfm_score like '[3-4][3-4][1-4]' then 'Lost Bad Customer' -- KH rời bỏ(trên 55 ngày)
        when rfm_score like '[3-4]2[1-4]' then 'Lost Customer'-- KH cũng rời bỏ nhưng có valued
        when rfm_score like '21[1-4]' then 'Almost Lost'-- KH tốt nhưng sắp lost những Kh Này
        when rfm_score like '11[2-4]' then 'Loyal Customers'
        when rfm_score like '[1-2][1-3]1' then 'Big Spenders'-- Chi nhiều tiền
        when rfm_score like '[1-2]4[1-4]' then 'New customers'--KH mới nên giao dích ít
        when rfm_score like '[3-4]1[1-4]' then 'Hibernating'-- ngủ đông (trước đó từng rất là tốt)
        when rfm_score like '[1-2][2-3][2-4]' then 'Potential Loyalists'-- Có tiềm năng
        else 'unknown' end as segment
    from table_score
)
SELECT segment, COUNT(customer_ID) as number_segment
from table_segment
GROUP by segment
