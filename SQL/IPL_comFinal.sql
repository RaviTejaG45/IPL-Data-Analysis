-- =====================================================
-- IPL DATA ANALYSIS USING SQL
-- =====================================================

CREATE TABLE matches (
    id INTEGER PRIMARY KEY,
    season VARCHAR(20),
    city TEXT,
    date DATE,
    match_type VARCHAR(50),
    player_of_match TEXT,
    venue TEXT,
    team1 TEXT,
    team2 TEXT,
    toss_winner TEXT,
    toss_decision VARCHAR(20),
    winner TEXT,
    result VARCHAR(30),
    result_margin NUMERIC(10,2),
    target_runs NUMERIC(10,2),
    target_overs NUMERIC(10,2),
    super_over VARCHAR(5),
    method TEXT,
    umpire1 TEXT,
    umpire2 TEXT
);

SELECT COUNT(*) FROM matches;

CREATE TABLE deliveries (
    match_id INTEGER REFERENCES matches(id),
    inning INTEGER,
    batting_team TEXT,
    bowling_team TEXT,
    over INTEGER,
    ball INTEGER,
    batter TEXT,
    bowler TEXT,
    non_striker TEXT,
    batsman_runs INTEGER,
    extra_runs INTEGER,
    total_runs INTEGER,
    extras_type TEXT,
    is_wicket INTEGER,
    player_dismissed TEXT,
    dismissal_kind TEXT,
    fielder TEXT
);

-- Q1. Which teams have the highest win percentage in IPL history?

SELECT team, matches_played, matches_won,
ROUND(mw.matches_won * 100.0 / mp.matches_played,2) AS winning_percentage
FROM (
    SELECT team, COUNT(*) AS matches_played
    FROM (
        SELECT team1 AS team FROM matches
        UNION ALL
        SELECT team2 AS team FROM matches
    )
    GROUP BY team
    ORDER BY matches_played DESC
) AS mp
JOIN (
    SELECT winner, COUNT(*) AS matches_won
    FROM matches
    WHERE winner IS NOT NULL
    GROUP BY winner
    ORDER BY COUNT(*) DESC
) AS mw
ON mp.team = mw.winner;


-- Q2. Who are the top 10 run-scorers in IPL history?

SELECT batter, SUM(batsman_runs) AS Total_runs
FROM deliveries
GROUP BY batter
ORDER BY Total_runs DESC
LIMIT 10;


-- Q3. Who are the top 3 run-scorers in each IPL season?

WITH season_runs AS (
    SELECT
        m.season,
        d.batter,
        SUM(d.batsman_runs) AS Runs_scored
    FROM matches m
    JOIN deliveries d ON d.match_id = m.id
    GROUP BY m.season, d.batter
),
ranked_batters AS (
    SELECT
        season,
        batter,
        Runs_scored,
        RANK() OVER (
            PARTITION BY season
            ORDER BY Runs_scored DESC
        ) AS batter_rank
    FROM season_runs
)
SELECT *
FROM ranked_batters
WHERE batter_rank <= 3;


-- Q4. Which batters have the highest strike rates with a minimum of 300 balls faced?

SELECT
    batter,
    SUM(batsman_runs) AS runs,
    COUNT(
        CASE
            WHEN extras_type IS DISTINCT FROM 'wides' THEN 1
        END
    ) AS balls_faced,
    ROUND(
        SUM(batsman_runs) * 100.0 /
        COUNT(CASE
            WHEN extras_type IS DISTINCT FROM 'wides' THEN 1
        END),
        2
    ) AS strike_rate
FROM deliveries
GROUP BY batter
HAVING COUNT(
    CASE
        WHEN extras_type IS DISTINCT FROM 'wides' THEN 1
    END
) >= 300
ORDER BY strike_rate DESC
LIMIT 10;


-- Q5. Who are the top 10 wicket-taking bowlers in IPL history?

SELECT bowler, SUM(is_wicket)
FROM deliveries
WHERE dismissal_kind NOT IN (
    'run out',
    'retired hurt',
    'retired out',
    'obstructing the field'
)
GROUP BY bowler
ORDER BY SUM(is_wicket) DESC;


-- Q6. Which bowlers have the best economy rates with a minimum of 400 legal balls?

SELECT
    bowler,
    SUM(CASE WHEN extras_type IN ('byes','legbyes') THEN 0 ELSE total_runs END) AS runs_given,
    COUNT(ball) AS balls,
    ROUND(SUM(total_runs) * 6.0 / COUNT(ball),2) AS economy
FROM deliveries
WHERE extras_type NOT IN ('wides','noballs') OR extras_type IS NULL
GROUP BY bowler
HAVING COUNT(ball) >= 400
ORDER BY economy ASC;


-- Q7. Which teams have improved or declined in wins compared with the previous season?

WITH team_wins AS (
    SELECT
        season,
        winner AS team,
        COUNT(*) AS wins
    FROM matches
    WHERE winner IS NOT NULL
    GROUP BY season, winner
),
previous AS (
    SELECT
        season,
        team,
        wins,
        LAG(wins) OVER (
            PARTITION BY team
            ORDER BY season
        ) AS previous_wins
    FROM team_wins
)
SELECT
    season,
    team,
    wins,
    previous_wins,
    wins - previous_wins AS win_change,
    CASE
        WHEN previous_wins IS NULL THEN 'No previous data'
        WHEN wins > previous_wins THEN 'Improved'
        WHEN wins < previous_wins THEN 'Declined'
        ELSE 'No change'
    END AS performance
FROM previous
ORDER BY team, season;


-- Q8. Which bowlers have taken the most wickets against each IPL team?

WITH bowler_wickets AS (
    SELECT
        bowler,
        batting_team,
        SUM(CASE WHEN is_wicket = 1 THEN 1 ELSE 0 END) AS wickets
    FROM deliveries
    WHERE dismissal_kind NOT IN (
        'run out',
        'retired hurt',
        'retired out',
        'obstructing the field'
    )
    OR dismissal_kind IS NULL
    GROUP BY bowler, batting_team
    ORDER BY COUNT(is_wicket) DESC
),
ranked_bowlers AS (
    SELECT *,
        RANK() OVER (
            PARTITION BY batting_team
            ORDER BY wickets DESC
        ) AS bowler_rank
    FROM bowler_wickets
)
SELECT *
FROM ranked_bowlers
WHERE bowler_rank <= 3
ORDER BY batting_team, bowler_rank;


-- Q9. Which batters score the most runs in different phases of an innings?

WITH runs_phase AS (
    SELECT
        batter,
        SUM(batsman_runs) AS runs,
        CASE
            WHEN over BETWEEN 1 AND 6 THEN 'powerplay'
            WHEN over BETWEEN 7 AND 15 THEN 'middle overs'
            WHEN over BETWEEN 16 AND 20 THEN 'death overs'
        END AS phase
    FROM deliveries
    GROUP BY batter, phase
),
batter_rank AS (
    SELECT *,
        RANK() OVER (
            PARTITION BY phase
            ORDER BY runs DESC
        ) AS batter_rank
    FROM runs_phase
)
SELECT *
FROM batter_rank
WHERE batter_rank <= 3;


-- Q10. Who are the top 10 players with the most Player of the Match awards?

SELECT player_of_match, COUNT(*)
FROM matches
GROUP BY player_of_match
ORDER BY COUNT(*) DESC
LIMIT 10;


-- Q11. Which fielders have taken the most catches in IPL history?

SELECT
    fielder,
    COUNT(*),
    COUNT(DISTINCT match_id) AS matches_played
FROM deliveries d
JOIN matches m ON d.match_id = m.id
WHERE dismissal_kind = 'caught'
GROUP BY fielder
ORDER BY COUNT(*) DESC;


-- Q12. Which teams have conceded the most extra runs in IPL history?

SELECT
    bowling_team,
    SUM(extra_runs),
    SUM(CASE WHEN extras_type = 'wides' THEN extra_runs ELSE 0 END) AS wides,
    SUM(CASE WHEN extras_type = 'noballs' THEN extra_runs ELSE 0 END) AS noballs,
    SUM(CASE WHEN extras_type = 'byes' THEN extra_runs ELSE 0 END) AS byes,
    SUM(CASE WHEN extras_type = 'legbyes' THEN extra_runs ELSE 0 END) AS legbyes
FROM deliveries
GROUP BY bowling_team
ORDER BY SUM(extra_runs) DESC;


-- Q13. Which bowlers have bowled the most maiden overs in IPL history?

WITH over_runs AS (
    SELECT
        match_id,
        inning,
        over,
        bowler,
        SUM(
            CASE
                WHEN extras_type IN ('byes','legbyes') THEN 0
                ELSE total_runs
            END
        ) AS runs_given
    FROM deliveries
    GROUP BY match_id, inning, over, bowler
    ORDER BY match_id, inning, over
)
SELECT
    bowler,
    COUNT(*) AS maiden_overs
FROM over_runs
WHERE runs_given = 0
GROUP BY bowler
ORDER BY maiden_overs DESC
LIMIT 10;


-- Q14. Which bowlers have dismissed each batter most frequently?

WITH bowler_diss AS (
    SELECT
        batter,
        bowler,
        COUNT(*) AS dismissals
    FROM deliveries
    WHERE is_wicket = 1
      AND dismissal_kind IS NOT NULL
      AND dismissal_kind NOT IN (
          'runout',
          'retired out',
          'retired hurt',
          'obstructing the field'
      )
    GROUP BY batter, bowler
),
ranked_bowlers AS (
    SELECT *,
        RANK() OVER (
            PARTITION BY batter
            ORDER BY dismissals DESC
        ) AS bowler_rank
    FROM bowler_diss
)
SELECT *
FROM ranked_bowlers
WHERE bowler_rank <= 3
ORDER BY dismissals DESC, bowler_rank;


-- Q15. Which IPL venues have the highest number of high-scoring matches?

WITH venue_scores AS (
    SELECT
        m.venue,
        d.match_id,
        SUM(d.total_runs) AS tot_runs
    FROM matches m
    JOIN deliveries d ON d.match_id = m.id
    GROUP BY m.venue, d.match_id
    ORDER BY tot_runs DESC
)
SELECT
    venue,
    COUNT(*) AS high_scored_matches
FROM venue_scores
WHERE tot_runs >= 350
GROUP BY venue
ORDER BY high_scored_matches DESC
LIMIT 10;