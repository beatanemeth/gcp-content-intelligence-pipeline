-- Data checks on the staging tables: one row per check and table.
-- `failures` is 0 when the check passes; the function logs an ERROR if any row is above 0.
--
-- The table names carry no dataset: the caller sets the staging dataset as the default.
-- By hand: bq query --use_legacy_sql=false --dataset_id=<project>:<staging dataset> < function/data_checks.sql
--
-- BigQuery checks each row's shape against the schema; these checks cover the
-- relations between rows.

-- Did the load deliver rows? An empty export would empty its table.
SELECT 'empty_table' AS check_name, 'article_categories' AS table_name, IF(COUNT(*) = 0, 1, 0) AS failures
FROM article_categories
UNION ALL
SELECT 'empty_table', 'articles', IF(COUNT(*) = 0, 1, 0) FROM articles
UNION ALL
SELECT 'empty_table', 'blog_categories', IF(COUNT(*) = 0, 1, 0) FROM blog_categories
UNION ALL
SELECT 'empty_table', 'blog_posts', IF(COUNT(*) = 0, 1, 0) FROM blog_posts
UNION ALL
SELECT 'empty_table', 'blog_tags', IF(COUNT(*) = 0, 1, 0) FROM blog_tags
UNION ALL
SELECT 'empty_table', 'members', IF(COUNT(*) = 0, 1, 0) FROM members

-- Does any _id appear twice?
UNION ALL
SELECT 'duplicate_keys', 'article_categories', COUNT(*) - COUNT(DISTINCT _id) FROM article_categories
UNION ALL
SELECT 'duplicate_keys', 'articles', COUNT(*) - COUNT(DISTINCT _id) FROM articles
UNION ALL
SELECT 'duplicate_keys', 'blog_categories', COUNT(*) - COUNT(DISTINCT _id) FROM blog_categories
UNION ALL
SELECT 'duplicate_keys', 'blog_posts', COUNT(*) - COUNT(DISTINCT _id) FROM blog_posts
UNION ALL
SELECT 'duplicate_keys', 'blog_tags', COUNT(*) - COUNT(DISTINCT _id) FROM blog_tags
UNION ALL
SELECT 'duplicate_keys', 'members', COUNT(*) - COUNT(DISTINCT _id) FROM members

-- Does every reference exist in its lookup table? CROSS JOIN UNNEST checks each ID of an array.
-- LEFT JOIN ... IS NULL, not NOT IN: NOT IN returns no row once the list holds a NULL.
UNION ALL
SELECT 'orphan_references', 'articles.category', COUNT(*)
FROM articles AS a
LEFT JOIN article_categories AS c ON c._id = a.category
WHERE c._id IS NULL
UNION ALL
SELECT 'orphan_references', 'blog_posts.categoryIds', COUNT(*)
FROM blog_posts AS p
CROSS JOIN UNNEST(p.categoryIds) AS category_id
LEFT JOIN blog_categories AS c ON c._id = category_id
WHERE c._id IS NULL
UNION ALL
SELECT 'orphan_references', 'blog_posts.tagIds', COUNT(*)
FROM blog_posts AS p
CROSS JOIN UNNEST(p.tagIds) AS tag_id
LEFT JOIN blog_tags AS t ON t._id = tag_id
WHERE t._id IS NULL
UNION ALL
SELECT 'orphan_references', 'blog_posts.memberId', COUNT(*)
FROM blog_posts AS p
LEFT JOIN members AS m ON m._id = p.memberId
WHERE m._id IS NULL

-- Does every article and post have a title? An empty title counts as missing.
UNION ALL
SELECT 'missing_titles', 'articles', COUNTIF(title IS NULL OR TRIM(title) = '') FROM articles
UNION ALL
SELECT 'missing_titles', 'blog_posts', COUNTIF(title IS NULL OR TRIM(title) = '') FROM blog_posts
