param([string]$ContainerName = 'wegotpets-permission-tests')
$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
if ($ContainerName -notmatch '^wegotpets-permission-tests[-a-z0-9]*$') { throw 'Only a WeGotPets test container is allowed.' }
# On its first start the postgres image runs a temporary server to set itself up,
# stops it, and only then starts the real one. The temporary server listens on
# the Unix socket alone, so asking over TCP waits for the real one.
function Wait-Database {
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    docker exec $ContainerName pg_isready --host 127.0.0.1 --username postgres | Out-Null
    if ($LASTEXITCODE -eq 0) { return }
    Start-Sleep -Milliseconds 500
  }
  docker logs --tail 30 $ContainerName
  throw 'The test database did not start in time.'
}
$existing = docker ps -a --filter "name=^/$ContainerName$" --format '{{.Names}}'
if ($existing) { throw "Test container already exists: $ContainerName. Use a fresh test name." }
$schemaPath = Join-Path $projectRoot 'supabase'
docker run --detach --name $ContainerName --label wegotpets.purpose=permission-tests --env POSTGRES_PASSWORD=local-test-only --mount "type=bind,source=$schemaPath,target=/tests,readonly" postgres:17-alpine
if ($LASTEXITCODE -ne 0) { throw 'Could not create isolated PostgreSQL container.' }
Wait-Database
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/local_schema.sql
if ($LASTEXITCODE -ne 0) { throw 'Fixture failed.' }
foreach ($migration in (Get-ChildItem -LiteralPath "$projectRoot\supabase\migrations" -Filter '*.sql' | Sort-Object Name)) {
  Write-Output "Applying $($migration.Name)"
  docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file "/tests/migrations/$($migration.Name)" --quiet
  if ($LASTEXITCODE -ne 0) { throw "Migration failed: $($migration.Name)" }
}
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/feature_access_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Permission behavior tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/signup_roles_test.sql
if ($LASTEXITCODE -ne 0) { throw 'New-account role protection tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/account_deletion_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Account deletion tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/findvet_public_toggle_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Find-a-vet public switch tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/permission_checks_once_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Once-per-statement permission check tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/content_delete_permissions_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Content delete permission tests failed.' }

docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/community_chat_safety_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Community chat and safety tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/community_feed_profiles_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Community feed and profile tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/community_push_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Community push tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/dog_parks_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Dog park tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/private_chats_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Private chat tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/meetups_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Meetups tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/rewards_foundation_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Rewards foundation tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/household_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Household tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/crash_reports_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Crash report tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/usage_counts_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Usage count tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/health_plans_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Yearly plan and insights tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/lost_alerts_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Lost mode tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/neighbourhood_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Neighbourhood tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/health_issues_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Health issue tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/ai_access_test.sql
if ($LASTEXITCODE -ne 0) { throw 'AI access tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/delete_my_account_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Self-service account deletion tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/administration_history_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Administration history tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/group_links_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Group link tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/contact_swap_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Contact swap tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/policy_speedups_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Policy speed-up tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/moderation_and_limits_test.sql
if ($LASTEXITCODE -ne 0) { throw 'Moderation and limits tests failed.' }
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/history_persistence_write.sql
if ($LASTEXITCODE -ne 0) { throw 'History persistence write failed.' }
docker restart $ContainerName | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Could not restart test database.' }
Wait-Database
docker exec $ContainerName psql --username postgres --set ON_ERROR_STOP=1 --file /tests/tests/history_persistence_read.sql
if ($LASTEXITCODE -ne 0) { throw 'History did not survive database restart.' }
Write-Output 'PostgreSQL migrations and feature permission tests passed.'
