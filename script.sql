create table user_events (
	user_id UInt32,
	event_type String,
	points_spent UInt32,
	event_time DateTime
) engine = MergeTree()
order by (event_time, user_id)
ttl event_time + interval 30 day;

create table user_events_agg (
	event_date Date,
	event_type String,
	unique_users AggregateFunction(uniq, UInt32),
	total_points AggregateFunction(sum, UInt32),
	actions_count AggregateFunction(count, UInt32)
) engine =  AggregatingMergeTree()
order by (event_date, event_type)
ttl event_date + interval 180 day;

create materialized view user_events_mv
to user_events_agg
as select
	toDate(event_time) as event_date,
	event_type,
	uniqState(user_id) as unique_users,
	sumState(points_spent) as total_points,
	countState(user_id) as actions_count
from user_events
group by event_date, event_type;

insert into user_events values
(1, 'login', 0, now() - interval 10 day),
(2, 'signup', 0, now() - interval 10 day),
(3, 'login', 0, now() - interval 10 day),
(1, 'login', 0, now() - interval 7 day),
(2, 'login', 0, now() - interval 7 day),
(3, 'purchase', 30, now() - interval 7 day),
(1, 'purchase', 50, now() - interval 5 day),
(2, 'logout', 0, now() - interval 5 day),
(4, 'login', 0, now() - interval 5 day),
(1, 'login', 0, now() - interval 3 day),
(3, 'purchase', 70, now() - interval 3 day),
(5, 'signup', 0, now() - interval 3 day),
(2, 'purchase', 20, now() - interval 1 day),
(4, 'logout', 0, now() - interval 1 day),
(5, 'login', 0, now() - interval 1 day),
(1, 'purchase', 25, now()),
(2, 'login', 0, now()),
(3, 'logout', 0, now()),
(6, 'signup', 0, now()),
(6, 'purchase', 100, now());


with user_first_date as (
    select
        user_id,
        min(toDate(event_time)) as first_date
    from user_events
    group by user_id
)
select 
    count(*) as total_users_day_0,
    countIf(has_returned = 1) as returned_in_7_days,
    round(countIf(has_returned = 1) * 100.0 / count(*), 2) as retention_7d_percent
from (
    select 
        ufd.user_id,
        ufd.first_date,
        if(count(ue.user_id) > 0, 1, 0) as has_returned
    from user_first_date ufd
    left join user_events ue on ufd.user_id = ue.user_id
        and toDate(ue.event_time) > ufd.first_date
        and toDate(ue.event_time) <= ufd.first_date + interval 7 day
    group by ufd.user_id, ufd.first_date
);

select 
    event_date,
    event_type,
    uniqMerge(unique_users) as unique_users,
    sumMerge(total_points) as total_spent,
    countMerge(actions_count) as total_actions 
from user_events_agg
where event_date >= today() - interval 30 day
group by event_date, event_type
order by event_date, event_type;

