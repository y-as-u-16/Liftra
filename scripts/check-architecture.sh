#!/usr/bin/env bash
#
# Enforces the dependency rules in docs/ARCHITECTURE.md.
# docs/ARCHITECTURE.md の依存ルールを機械的に検証する。
#
# A written rule that nothing checks is a rule that decays.
# 検証されない規約は必ず腐る。本スクリプトは設計書の実行可能な半身である。
#
# Usage: ./scripts/check-architecture.sh

set -uo pipefail

APP=Liftra
violations=0

fail() {
  echo "::error file=$1,line=$2::$3"
  violations=$((violations + 1))
}

# Prints "file:line:text" for each match of $1 (ERE) under the given paths.
# 指定したパス配下で正規表現に一致した行を「ファイル:行:本文」で出力する。
scan() {
  local pattern=$1
  shift
  local paths=()
  for path in "$@"; do
    [ -e "$path" ] && paths+=("$path")
  done
  [ ${#paths[@]} -eq 0 ] && return 0
  grep -rnE "$pattern" "${paths[@]}" --include='*.swift' 2>/dev/null
}

layer_dirs() {
  find "$APP/Features" -type d -name "$1" 2>/dev/null
}

DOMAIN_DIRS=$(layer_dirs Domain)
DATA_DIRS=$(layer_dirs Data)
PRESENTATION_DIRS=$(layer_dirs Presentation)

# --- Rule 1: Domain must not import frameworks ------------------------------
# Domain はフレームワークを import しない（ARCHITECTURE.md #1）
while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "Domain must not import UI/persistence/system frameworks (ARCHITECTURE.md #1) / Domain 層はフレームワークを import できません"
done < <(scan '^import (SwiftUI|SwiftData|UIKit|AppIntents|ActivityKit|WidgetKit|StoreKit|Combine|HealthKit)$' $DOMAIN_DIRS)

# --- Rule 2: Domain entities must not be SwiftData models ------------------
# Domain に @Model を付けない（ARCHITECTURE.md #2）
while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "Domain types must not be @Model (ARCHITECTURE.md #2) / Domain の型に @Model は使えません"
done < <(scan '@Model' $DOMAIN_DIRS)

# --- Rule 3: Domain carries no user-facing text ----------------------------
# Domain は利用者向けの文言を持たない（ARCHITECTURE.md #3）
while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "Domain must not hold user-facing text; add it in Core/Localization (ARCHITECTURE.md #3) / 文言は Core/Localization に置いてください"
done < <(scan 'LocalizedStringResource|String\(localized:|NSLocalizedString' $DOMAIN_DIRS)

# --- Rule 4: Presentation must not touch SwiftData -------------------------
# Presentation から SwiftData・HealthKit を直接触らない（ARCHITECTURE.md #4）
while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "Presentation must go through UseCases, not SwiftData or HealthKit (ARCHITECTURE.md #4) / 画面から SwiftData・HealthKit を直接操作しないでください"
done < <(scan '^import SwiftData$|^import HealthKit$|HKHealthStore|@Query|ModelContext|ModelContainer|FetchDescriptor' $PRESENTATION_DIRS)

# --- Rule 5: Integrations must go through UseCases -------------------------
# App Intent などの外部入口は UseCase だけを呼ぶ（ARCHITECTURE.md #5）
#
# Siri から操作しても画面から操作しても同じ記録ルールを通すため（設計書 6.2）。
while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "Integrations must call UseCases, not repositories or SwiftData (ARCHITECTURE.md #5) / 外部入口からは UseCase だけを呼んでください"
done < <(scan '^import SwiftData$|@Query|ModelContext|FetchDescriptor|[A-Za-z]+Repository\b' "$APP/Integrations")

# --- Rule 6: Inner layers must not depend on outer layers ------------------
# Domain は Data・Presentation・Integrations の型を参照しない（ARCHITECTURE.md #6）
#
# Single-target builds need no import, so the compiler stays silent about this
# direction. Checking import lines alone misses it entirely.
# 単一ターゲットでは import が要らないため、コンパイラはこの逆流に沈黙する。
OUTER_TYPES=$(grep -rhoE '^(final class|class|struct|enum|actor|protocol) +[A-Za-z_][A-Za-z0-9_]*' \
  $DATA_DIRS $PRESENTATION_DIRS "$APP/Integrations" "$APP/App" --include='*.swift' 2>/dev/null \
  | awk '{print $NF}' | sort -u | paste -sd'|' -)

if [ -n "$OUTER_TYPES" ]; then
  while IFS=: read -r file line _; do
    [ -z "$file" ] && continue
    fail "$file" "$line" "Domain must not reference outer-layer types (ARCHITECTURE.md #6) / Domain は外側の層の型を参照できません"
  done < <(scan "\\b($OUTER_TYPES)\\b" $DOMAIN_DIRS)
fi

# --- Rule 7: No screen-scoped repositories ---------------------------------
# Repository は画面単位ではなく集約単位（ARCHITECTURE.md #7）
while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "Repositories are per aggregate, not per screen (ARCHITECTURE.md #7) / Repository は集約単位で作ってください"
done < <(scan 'protocol +(Home|History|Analytics|Settings|WorkoutLog|Calendar)Repository' "$APP")

# --- Rule 8: SwiftData models stay CloudKit-compatible ---------------------
# SwiftData のモデルに unique 制約を付けない（ARCHITECTURE.md #8）
while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "CloudKit sync rejects unique constraints (ARCHITECTURE.md #8) / CloudKit 同期に備え unique 制約は付けません"
done < <(scan '@Attribute\(\.unique|#Unique' "$APP")

# --- Rules 9 and 10: the Watch app and Shared stay out of Domain ------------
# Watch アプリは SwiftData・Repository・Domain を参照しない（ARCHITECTURE.md #9）
# Shared は Domain を参照しない（ARCHITECTURE.md #10）
#
# Both build into targets without Domain, so the compiler would catch a direct
# use. Shared also builds into the app, where a Domain reference compiles fine
# until the Watch target breaks; the Watch app must not grow its own rules.
# Shared はアプリにも入るため、Domain を参照してもアプリでは通り、Watch で初めて壊れる。
DOMAIN_TYPES=$(grep -rhoE '^(final class|class|struct|enum|actor|protocol) +[A-Za-z_][A-Za-z0-9_]*' \
  $DOMAIN_DIRS --include='*.swift' 2>/dev/null \
  | awk '{print $NF}' | sort -u | paste -sd'|' -)

while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "The Watch app shows values and sends commands only; it must not use SwiftData or repositories (ARCHITECTURE.md #9) / Watch アプリから SwiftData・Repository を使わないでください"
done < <(scan '^import SwiftData$|@Query|ModelContext|[A-Za-z]+Repository\b' LiftraWatch)

if [ -n "$DOMAIN_TYPES" ]; then
  while IFS=: read -r file line _; do
    [ -z "$file" ] && continue
    fail "$file" "$line" "The Watch app must not reference Domain types (ARCHITECTURE.md #9) / Watch アプリは Domain の型を参照できません"
  done < <(scan "\\b($DOMAIN_TYPES)\\b" LiftraWatch)

  while IFS=: read -r file line _; do
    [ -z "$file" ] && continue
    fail "$file" "$line" "Shared must not reference Domain types; pass display values instead (ARCHITECTURE.md #10) / Shared は Domain の型を参照できません。表示用の値を渡してください"
  done < <(scan "\\b($DOMAIN_TYPES)\\b" Shared)
fi

# --- Result ----------------------------------------------------------------
if [ "$violations" -gt 0 ]; then
  echo ""
  echo "Architecture check failed: $violations violation(s)."
  echo "アーキテクチャ検査に失敗しました: 違反 $violations 件"
  echo "See docs/ARCHITECTURE.md / 詳細は docs/ARCHITECTURE.md を参照してください"
  exit 1
fi

echo "Architecture check passed. / アーキテクチャ検査に合格しました。"
