# Cases for the create-multi-repo-symlinks script.
#
# Sourced by tests/run-tests.sh, which provides the workspace helpers, the
# fixtures and the assertions.

test_repo_symlinks_requires_arguments() {
  setup repo-symlinks-no-args
  run create-multi-repo-symlinks
  rc_is 1
  has '[error] no folder paths given'
}

test_repo_symlinks_links_and_reruns() {
  setup repo-symlinks-basic
  mkdir -p "$WS/outside/my-backend" "$WS/outside/my-frontend" "$WS/root"
  WS=$WS/root
  run create-multi-repo-symlinks ../outside/my-backend ../outside/my-frontend
  rc_is 0
  has '[linked] my-backend — -> ../outside/my-backend'
  has '[linked] my-frontend — -> ../outside/my-frontend'
  has 'summary: linked=2 skipped=0 problems=0'
  links_to my-backend ../outside/my-backend
  run create-multi-repo-symlinks ../outside/my-backend ../outside/my-frontend
  has 'summary: linked=2 skipped=0 problems=0'
  links_to my-frontend ../outside/my-frontend
}

test_repo_symlinks_basename_collision() {
  setup repo-symlinks-collision
  mkdir -p "$WS/a/shared" "$WS/b/shared"
  run create-multi-repo-symlinks a/shared b/shared
  rc_is 0
  has 'link name given 2 times'
  missing shared
  has 'status: attention'
}

test_repo_symlinks_custom_name() {
  setup repo-symlinks-custom-name
  mkdir -p "$WS/a/shared" "$WS/b/shared"
  run create-multi-repo-symlinks a/shared b/shared=shared-b
  rc_is 0
  has '[linked] shared — -> a/shared'
  has '[linked] shared-b — -> b/shared'
  has 'status: ok'
  links_to shared a/shared
  links_to shared-b b/shared
}

test_repo_symlinks_custom_name_collision() {
  setup repo-symlinks-custom-name-collision
  mkdir -p "$WS/a/one" "$WS/b/two"
  run create-multi-repo-symlinks a/one=same b/two=same
  rc_is 0
  has 'link name given 2 times'
  missing same
}

test_repo_symlinks_rejects_empty_name() {
  setup repo-symlinks-empty-name
  mkdir -p "$WS/a/one"
  run create-multi-repo-symlinks a/one=
  rc_is 0
  has "[skipped] a/one — invalid link name ''"
  missing one
  has 'status: attention'
}

test_repo_symlinks_equals_in_path() {
  setup repo-symlinks-equals-in-path
  mkdir -p "$WS/a=b/repo"
  run create-multi-repo-symlinks a=b/repo
  rc_is 0
  links_to repo a=b/repo
}

test_repo_symlinks_missing_target() {
  setup repo-symlinks-missing-target
  run create-multi-repo-symlinks ../nowhere
  rc_is 0
  has '[skipped] nowhere — not an existing directory'
  missing nowhere
}

test_repo_symlinks_keeps_real_content() {
  setup repo-symlinks-real-content
  mkdir -p "$WS/outside/my-backend" "$WS/root/my-backend"
  printf 'keep me\n' >"$WS/root/my-backend/file.txt"
  WS=$WS/root
  run create-multi-repo-symlinks ../outside/my-backend
  rc_is 0
  has '[skipped] my-backend — exists and is not a symlink'
  is_real_dir my-backend
  exists my-backend/file.txt
}

test_repo_symlinks_refuses_self_link() {
  setup repo-symlinks-self
  run create-multi-repo-symlinks .
  rc_is 0
  has 'would be a self-link'
}

test_repo_symlinks_repoints_stale_link() {
  setup repo-symlinks-stale
  mkdir -p "$WS/outside/my-backend" "$WS/root"
  WS=$WS/root
  ln -s ../gone/my-backend "$WS/my-backend"
  run create-multi-repo-symlinks ../outside/my-backend
  rc_is 0
  links_to my-backend ../outside/my-backend
  has 'status: ok'
}
