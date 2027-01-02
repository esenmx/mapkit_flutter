#!/bin/bash
# The iOS native tests, then the integration tests, on a throwaway iPhone 17
# simulator with the newest installed iOS of the given major version.
#
# Usage: ios-tests.sh <iOS major version>   (from the repository root)
set -euo pipefail

major=${1:?usage: ios-tests.sh <iOS major version>}
results=${RUNNER_TEMP:-$(mktemp -d)}
BUILD_BOUND=720
HANDSHAKE_BOUND=120
IDLE_BOUND=240
TEARDOWN_BOUND=20

bounded() {
  local secs="$1"; shift
  perl -e '
    use POSIX qw(WNOHANG);
    use Time::HiRes qw(sleep time);
    my $t = shift;
    my $pid = fork // die "fork: $!";
    if (!$pid) {
      setpgrp(0, 0);
      exec @ARGV or die "exec failed: $!";
    }
    my $deadline = time() + $t;
    while (1) {
      my $r = waitpid($pid, WNOHANG);
      if ($r == $pid) {
        exit(($? & 127) ? 128 + ($? & 127) : ($? >> 8));
      }
      if (time() >= $deadline) {
        kill "TERM", -$pid;
        my $kill_at = time() + 15;
        while (time() < $kill_at) {
          last if waitpid($pid, WNOHANG) == $pid;
          sleep 0.2;
        }
        kill "KILL", -$pid;
        waitpid($pid, 0);
        exit 142;
      }
      sleep 0.25;
    }
  ' "$secs" "$@"
}

run_supervised() {
  perl -e '
    use IO::Select;
    use POSIX qw(WNOHANG);
    use Time::HiRes qw(sleep time);
    $| = 1;
    $SIG{PIPE} = "IGNORE";
    my ($build_b, $handshake_b, $idle_b, $teardown_b, @cmd) = @ARGV;
    pipe(my $rd, my $wr) or die "pipe: $!";
    my $pid = fork // die "fork: $!";
    if (!$pid) {
      setpgrp(0, 0);
      close $rd;
      open STDOUT, ">&", $wr or die "dup stdout: $!";
      open STDERR, ">&", $wr or die "dup stderr: $!";
      close $wr;
      exec @cmd or die "exec failed: $!";
    }
    close $wr;
    my $sel = IO::Select->new($rd);
    my $phase = "BUILD";
    my $bound = $build_b;
    my $deadline = time() + $bound;
    my $buf = "";
    my ($exited, $status, $drain_deadline) = (0, 0, 0);
    while (1) {
      my $now = time();
      if (!$exited && waitpid($pid, WNOHANG) == $pid) {
        $exited = 1;
        $status = $?;
        $drain_deadline = $now + 1.0;
      }
      if ($exited && $now >= $drain_deadline) {
        kill "TERM", -$pid;
        close $rd;
        last;
      }
      if (!$exited && $now >= $deadline) {
        print STDERR "\n[watchdog] timed out after ${bound}s in phase $phase\n";
        kill "TERM", -$pid;
        my $kill_at = time() + 15;
        while (time() < $kill_at) {
          last if waitpid($pid, WNOHANG) == $pid;
          sleep 0.2;
        }
        kill "KILL", -$pid;
        waitpid($pid, 0);
        close $rd;
        exit 142;
      }
      my $wait = ($exited ? $drain_deadline : $deadline) - $now;
      $wait = 0.05 if $wait < 0.05;
      $wait = 1.0 if $wait > 1.0;
      if ($sel->can_read($wait)) {
        my $chunk = "";
        my $n = sysread($rd, $chunk, 8192);
        if (defined($n) && $n > 0) {
          print STDOUT $chunk;
          $buf .= $chunk;
          while ($buf =~ s/^([^\r\n]*)[\r\n]+//) {
            my $line = $1;
            if ($phase eq "BUILD" && $line =~ /Xcode build done\./) {
              $phase = "HANDSHAKE";
              $bound = $handshake_b;
              $deadline = time() + $bound;
            } elsif ($line =~ /All tests passed!/) {
              $phase = "TEARDOWN";
              $bound = $teardown_b;
              $deadline = time() + $bound;
            } elsif (($line =~ /\d+:\d+\s+\+\d+/ && $line !~ /loading /)
                     || $line =~ /snapshot-oracle:|leak-oracle/) {
              $phase = "RUNNING";
              $bound = $idle_b;
              $deadline = time() + $bound;
            }
          }
        } else {
          close $rd;
          last;
        }
      }
    }
    if (!$exited) {
      waitpid($pid, 0);
      $status = $?;
    }
    exit(($status & 127) ? 128 + ($status & 127) : ($status >> 8));
  ' "$BUILD_BOUND" "$HANDSHAKE_BOUND" "$IDLE_BOUND" "$TEARDOWN_BOUND" "$@"
}

recycle_sim() {
  xcrun simctl shutdown "$udid" || true
  sleep 5
  boot_sim || echo "::warning::simulator failed to reboot after recycle"
}

boot_sim() {
  bounded 600 xcrun simctl bootstatus "$udid" -b
  # Warm simctl spawn + logd before flutter test races `log stream` against `simctl launch`.
  xcrun simctl spawn "$udid" log show --last 1s >/dev/null 2>&1 || true
}

# Without a runtime, simctl picks the newest one that supports the device. Some
# don't: GitHub's image has an iOS 27.1 and a 27.2 for the iPhone Duo alone.
udid=$(xcrun simctl create "mapkit_flutter tests" "iPhone 17")
cleanup() {
  rm -f integration_test/_all_test.dart
  xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
  xcrun simctl delete "$udid" || true
}
trap cleanup EXIT
runtime=$(xcrun simctl list devices -j | jq -r --arg udid "$udid" \
  '.devices | to_entries[] | select(any(.value[]; .udid == $udid)) | .key')
echo "iPhone 17, $runtime, $udid"
case $runtime in
  *.iOS-"$major"-*) ;;
  *) echo "::error::no iOS $major simulator runtime supports the iPhone 17"; xcrun simctl list runtimes; exit 1 ;;
esac
cd example

# Xcode's package resolution sometimes hangs: bound it and try once more.
bounded 300 flutter build ios --config-only --simulator \
  || bounded 300 flutter build ios --config-only --simulator
# Flutter's own settings for a simulator: `flutter test` below reuses this build.
export FLUTTER_XCODE_SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
native_tests() {
  xcodebuild "$@" -workspace ios/Runner.xcworkspace -scheme Runner -sdk iphonesimulator \
    -destination "id=$udid" -parallel-testing-enabled NO -quiet \
    BUILD_DIR="$PWD/build/ios" ONLY_ACTIVE_ARCH=YES ARCHS=arm64 COMPILER_INDEX_STORE_ENABLE=NO \
    SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
}
# For ten minutes after its first start a simulator keeps GitHub's three cores
# busy, and a build takes three times as long: build first, start it then.
native_tests build-for-testing
echo "Built the native tests; starting the simulator"
boot_sim
echo "Running the native tests"
native_tests test-without-building -resultBundlePath "$results/ios-native.xcresult" || {
  rc=$?
  # -quiet hides why a test failed: the result bundle still knows.
  xcrun xcresulttool get test-results summary --path "$results/ios-native.xcresult" \
    | jq -r '.testFailures[] | "\(.testIdentifierString): \(.failureText)"' || true
  exit "$rc"
}

# All integration tests in one app launch, under a phase-aware process-group
# supervisor: a simulator handshake hang fails in 120 s, not 15 min per file.
bundle=integration_test/_all_test.dart
{
  echo "import 'package:flutter_test/flutter_test.dart';"
  echo "import 'package:integration_test/integration_test.dart';"
  i=0
  for t in integration_test/*_test.dart; do
    [ "$t" = "$bundle" ] && continue
    echo "import '${t#integration_test/}' as t$i;"
    i=$((i+1))
  done
  echo "void main() {"
  echo "  IntegrationTestWidgetsFlutterBinding.ensureInitialized();"
  i=0
  for t in integration_test/*_test.dart; do
    [ "$t" = "$bundle" ] && continue
    echo "  group('${t#integration_test/}', t$i.main);"
    i=$((i+1))
  done
  echo "}"
} > "$bundle"

real_failures=0
for attempt in 1 2 3 4; do
  out="$(mktemp)"
  rc=0
  run_supervised flutter test -r expanded "$bundle" -d "$udid" 2>&1 | tee "$out" || rc=$?
  if [ "$rc" -eq 0 ]; then
    rm -f "$out"
    exit 0
  fi
  # Salvage before timeout/failure classification: `-r expanded` prints
  # `All tests passed!` before host teardown, which can still hang or fail.
  if grep -qE '\+[1-9][0-9]*([[:space:]]+~[0-9]+)?: All tests passed!' "$out" \
      && ! grep -qE 'Some tests failed|\[E\]' "$out"; then
    echo "::warning::integration bundle passed on-device (rc=$rc); ignoring host teardown failure"
    rm -f "$out"
    exit 0
  fi
  if grep -q 'Some tests failed' "$out"; then
    real_failures=$((real_failures + 1))
    if [ "$real_failures" -ge 2 ]; then
      echo "::error::integration bundle failed assertions twice"
      rm -f "$out"
      exit 1
    fi
    echo "::warning::integration bundle failed assertions on attempt $attempt; recycling and retrying once"
  elif [ "$rc" -eq 142 ] || grep -q 'Error waiting for a debug connection' "$out"; then
    echo "::warning::integration bundle stalled or lost simulator debug connection on attempt $attempt (rc=$rc); recycling"
  else
    echo "::warning::integration bundle exited rc=$rc on attempt $attempt; recycling"
  fi
  rm -f "$out"
  [ "$attempt" -eq 4 ] && {
    echo "::error::integration bundle failed after 4 attempts"
    exit 1
  }
  recycle_sim
done
