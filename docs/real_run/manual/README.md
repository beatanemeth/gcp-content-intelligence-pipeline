# Records of the real GCP run

> **Real GCP deployment:** the terminal output and the Console screenshots of one run. The commands below are the [plain runbook](../../deployment/manual/runbook_part_b_deployment.md) ones; the [recorded runbook](../../deployment/manual/runbook_part_b_deployment_recorded.md) runs each one as `( set -x; <command> ) 2>&1 | tee <file>` to save its output.

- **Order:** the prefix is the runbook step (`s3.2` = part 3, step 2).
- **Commands:** from the repository root. `$PROJECT_ID` is the shell variable set in [Before you start](../../deployment/manual/runbook_part_b_deployment.md#before-you-start).
- **Data:** a real export in the git-ignored `data/raw/` ([step 1.5](../../deployment/manual/runbook_part_b_deployment.md#15-the-data)), not the dummy data: 18 articles and 113 blog posts.
- **Source:** the run was made from a separate working copy during the refactor, before its code was merged here; the function, the Terraform code, the scripts and the dummy data are identical to this repository's.
- **Placeholders:** in the terminal output (the `.txt` files), `YOUR_PROJECT_ID`, `YOUR_PROJECT_NUMBER` and `YOUR_EMAIL` replace the real values. `YOUR_SUFFIX` replaces the random bucket suffix in each of its forms, and `YOUR_SERVICE_HASH` the hash in the function's Cloud Run URL.
- **Screenshots:** in [snapshots/](snapshots/); grey boxes cover the private values. The Console shows local time (UTC+1); the terminal records show UTC.
- **Not recorded:** part 1, the local set-up before the records start, and the optional screenshot `s3.2_data_bucket_lifecycle.png`.

<br>

## Terminal output and screenshots

| File | Shows | Command |
| --- | --- | --- |
| [`s2.1_plan.txt`](s2.1_plan.txt) | The plan: 37 to add | `terraform -chdir=terraform/envs/dev plan -out=dev.tfplan` |
| [`s2.2_apply.txt`](s2.2_apply.txt) | The apply of the saved plan: 37 added; the output `data_bucket_name` | `terraform -chdir=terraform/envs/dev apply dev.tfplan` |
| [`s3.1_upload.txt`](s3.1_upload.txt)<br>[`s3.1_raw_blogs.png`](snapshots/s3.1_raw_blogs.png) | The upload of both groups; the raw blog files and the `_READY` marker in the data bucket | `scripts/upload_data.sh data/raw` |
| [`s3.2_function_logs.txt`](s3.2_function_logs.txt)<br>[`s3.2_processed_blogs.png`](snapshots/s3.2_processed_blogs.png) | 6 files loaded, with no `WARNING` or `ERROR`; the processed blog files. The 2 article files appear twice because Eventarc delivered their event twice; the second load replaced the rows of the first. | `gcloud logging read 'resource.type="cloud_run_revision" AND resource.labels.service_name="content-pipeline-dev-processor" AND (log_id("run.googleapis.com/stdout") OR log_id("run.googleapis.com/stderr"))' --project="$PROJECT_ID" --freshness=1h --limit=50 --format="value(timestamp, severity, textPayload)"` |
| [`s3.2_function_metrics.png`](snapshots/s3.2_function_metrics.png) | The function's Cloud Run metrics: requests, latencies and instances around the upload | In the Console: **Cloud Run**, the service `content-pipeline-dev-processor`, **Observability**, **Metrics** |
| [`s4.1_data_checks.txt`](s4.1_data_checks.txt) | 18 data checks, each with 0 failures | `bq query --project_id="$PROJECT_ID" --use_legacy_sql=false --location=europe-west1 --dataset_id="$PROJECT_ID:content_pipeline_dev_staging" < function/data_checks.sql` |
| [`s4.2_views.txt`](s4.2_views.txt) | The 9 views, each with rows | `for view in content_pipeline_dev_cleaned.{articles,blog_posts,content} content_pipeline_dev_analysis.{content_per_month,tag_frequency,top_posts_per_category,article_text_stats,engagement_by_category,blog_post_view_velocity}; do bq query --project_id="$PROJECT_ID" --use_legacy_sql=false --location=europe-west1 --format=csv "SELECT '$view' AS view, COUNT(*) AS row_count FROM $view"; done` |
| [`s4.3_tag_frequency.txt`](s4.3_tag_frequency.txt) | The 20 most used tags | `bq query --project_id="$PROJECT_ID" --use_legacy_sql=false --location=europe-west1 "SELECT content_type, tag, uses FROM content_pipeline_dev_analysis.tag_frequency ORDER BY uses DESC, tag LIMIT 20"` |
| [`s4.3_articles_per_category.png`](snapshots/s4.3_articles_per_category.png) | Articles per category | In the BigQuery Console: `SELECT a.category, COUNT(*) AS articles FROM content_pipeline_dev_cleaned.articles AS a GROUP BY a.category ORDER BY articles DESC;` |
| [`s4.3_blog_posts_per_category.png`](snapshots/s4.3_blog_posts_per_category.png) | Blog posts and their average views per category | In the BigQuery Console: `SELECT category, COUNT(*) AS posts, ROUND(AVG(p.metrics.views), 1) AS avg_views FROM content_pipeline_dev_cleaned.blog_posts AS p CROSS JOIN UNNEST(p.categories) AS category GROUP BY category ORDER BY posts DESC;` |
| [`s4.3_content_per_year.png`](snapshots/s4.3_content_per_year.png) | Articles and blog posts per year | In the BigQuery Console: `SELECT EXTRACT(YEAR FROM c.published_date) AS year, c.content_type, COUNT(*) AS items FROM content_pipeline_dev_cleaned.content AS c GROUP BY year, c.content_type ORDER BY year, c.content_type;` |
| [`s5.1_destroy.txt`](s5.1_destroy.txt) | The destroy: 37 destroyed | `terraform -chdir=terraform/envs/dev destroy` |
| [`s5.2_state_list.txt`](s5.2_state_list.txt) | An empty state: only the traced command | `terraform -chdir=terraform/envs/dev state list` |
