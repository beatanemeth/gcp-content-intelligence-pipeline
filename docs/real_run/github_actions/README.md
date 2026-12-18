# Records of a GitHub Actions run

> **Real GCP deployment from GitHub Actions:** one successful cycle. The [Deploy workflow](../../../.github/workflows/deploy.yml) (Deploy #1, its second attempt, 6 minutes 30 seconds) deployed Part B, ran it on the dummy data and checked the result. The [Destroy workflow](../../../.github/workflows/destroy.yml) (Destroy #1, 1 minute 18 seconds) then removed Part B. GitHub deletes a run's logs after 90 days, so these files keep the proof. The steps are in the [GitHub Actions deployment runbook](../../deployment/github_actions/runbook_part_b_deployment.md).

- **Data:** the dummy data in `data/dummy_raw/`: 12 articles and 75 blog posts.
- **Masked values:** GitHub shows the secrets and the project number as `***`.
- **Replaced values:** GitHub does not mask the bucket suffix and the Cloud Run URL hash, so the logs show them as `YOUR_SUFFIX` and `YOUR_SERVICE_HASH`, as in the [manual run's records](../manual/README.md).
- **Filtered:** the terminal colour codes and a warning that `bq` prints about its own Python packages are removed, as in [step 4.2](../../deployment/github_actions/runbook_part_b_deployment.md#42-the-logs) of the runbook.
- **Times:** the logs show UTC.

<br>

## Files

| File                                 | Shows                                                                                                | Workflow steps                                   |
| ------------------------------------ | ---------------------------------------------------------------------------------------------------- | ------------------------------------------------ |
| [`run_deploy.png`](run_deploy.png)   | The Deploy run's page: the job `cycle` and every step in green                                       | Deploy: all                                      |
| [`run_deploy.txt`](run_deploy.txt)   | 7 attempts of the data checks, the last with 0 failures; the 9 views, each with rows                 | Deploy: `Data checks`, `Every view returns rows` |
| [`run_destroy.png`](run_destroy.png) | The Destroy run's page: the job `destroy` and every step in green                                    | Destroy: all                                     |
| [`run_destroy.txt`](run_destroy.txt) | Every attribute of the 37 resources, `Destroy complete! Resources: 37 destroyed.` and an empty state | Destroy: `Destroy`                               |
