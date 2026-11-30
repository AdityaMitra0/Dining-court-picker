#!/bin/bash

# Dining Court Picker
# Retrieves Purdue dining menus.

BASE_URL="https://api.hfs.purdue.edu/menus/v2"

# Check required tools.
check_dependencies() {
    if ! command -v curl &> /dev/null; then
        echo "Error: curl is required."
        exit 1
    fi

    if ! command -v jq &> /dev/null; then
        echo "Error: jq is required."
        exit 1
    fi
}

# Display usage instructions.
show_usage() {
    echo "Usage: ./src/dining-picker.sh <date>"
    echo "Example: ./src/dining-picker.sh 2026-11-30"
}


# Return cached data or download it if it hasn't been saved yet.
get_cached_response() {
    local url="$1"
    local cache_file="$2"

    if [ -f "$cache_file" ]; then
        cat "$cache_file"
    else
        mkdir -p data/cache

        local response
        response=$(curl -fsS "$url") || return 1

        echo "$response" > "$cache_file"
        echo "$response"
    fi
}


# Remove foods matching the user's excluded food preferences.
filter_menu() {
    jq --rawfile prefs data/preferences.txt '
        def excluded($name):
            (
                $prefs
                | split("\n")
                | map(gsub("^\\s+|\\s+$"; ""))
                | map(select(length > 0 and (startswith("#") | not) and (contains("=") | not)))
            ) as $terms
            | any($terms[]; . as $term | ($name | ascii_downcase | contains($term | ascii_downcase)));

        .Meals |= map(
            .Stations |= map(
                .Items |= map(select(excluded(.Name) | not))
            )
        )
    '
}


# Retrieve and display one dining court's menu.
get_menu() {
    local location="$1"
    local date="$2"

    local court_score=0
    local item_count=0

    local protein_weight
    protein_weight=$(awk -F= '$1 == "protein" {print $2}' data/preferences.txt)

    local calories_weight
    calories_weight=$(awk -F= '$1 == "calories" {print $2}' data/preferences.txt)

    protein_weight=${protein_weight:-1}
    calories_weight=${calories_weight:-1}

    echo "================================"
    echo "Dining Court: $location"
    echo "================================"

    local response
    response=$(get_cached_response \
    "$BASE_URL/locations/$location/$date" \
    "data/cache/menu_${location}_${date}.json")

    if [ -z "$response" ]; then
        echo "Error: Unable to retrieve menu for $location."
        echo
        return
    fi

    if echo "$response" | jq -e '.ExceptionMessage' > /dev/null 2>&1; then
        echo "Could not retrieve menu for $location."
        echo
        return
    fi

    #uses filtered data to filter items in menu (add later)
    response=$(echo "$response" | filter_menu)

    if [ -z "$response" ]; then
        echo "Error: Unable to retrieve menu for $location."
        echo
        return
    fi

    echo "$response" | jq -r '
        .Meals[]? |
        "MEAL: \(.Name)",
        (
            .Stations[]? |
            "  Station: \(.Name)",
            (
                .Items[]? |
                "    - \(.Name)"
            )
        ),
        ""
    '

    echo "NUTRITION INFORMATION"

    for item_id in $(echo "$response" | jq -r '
        .Meals[]?.Stations[]?.Items[]? |
        select(.NutritionReady == true) |
        .ID
    '); do

        local item_response
        item_response=$(get_cached_response \
            "$BASE_URL/items/$item_id" \
            "data/cache/item_${item_id}.json")

        if [ -z "$item_response" ]; then
            echo "  Nutrition unavailable for item $item_id."
            continue
        fi

        local item_name
        item_name=$(echo "$item_response" | jq -r '.Name')

        local calories
        calories=$(echo "$item_response" | jq -r '
            .Nutrition[]? |
            select(.Name == "Calories") |
            .LabelValue // "N/A"
        ')

        local protein
        protein=$(echo "$item_response" | jq -r '
            .Nutrition[]? |
            select(.Name == "Protein") |
            .LabelValue // "N/A"
        ')

        echo "  $item_name: $calories calories | $protein protein"

        local protein_value
        protein_value=$(echo "$item_response" | jq -r '
            .Nutrition[]? |
            select(.Name == "Protein") |
            .Value // 0
        ')

        local calories_value
        calories_value=$(echo "$item_response" | jq -r '
            .Nutrition[]? |
            select(.Name == "Calories") |
            .Value // 0
        ')

        if [[ "$protein_value" =~ ^[0-9]+([.][0-9]+)?$ ]] && [[ "$calories_value" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
            local item_score
            item_score=$(awk -v p="$protein_value" \
                -v c="$calories_value" \
                -v pw="$protein_weight" \
                -v cw="$calories_weight" \
                'BEGIN {print (p * pw) + (c / 100 * cw)}')

            court_score=$(awk -v total="$court_score" \
                -v score="$item_score" \
                'BEGIN {print total + score}')

            item_count=$((item_count + 1))
        fi
    done

    echo

    if [ "$item_count" -gt 0 ]; then
        court_score=$(awk -v total="$court_score" \
            -v count="$item_count" \
            'BEGIN {printf "%.2f", total / count}')

        echo "Average Court Score: $court_score"

        echo "$location|$court_score" >> "$score_file"
    else
        echo "No nutrition data available for scoring."
    fi
}

# Retrieve all residential dining court names.
get_locations() {
    local locations
    locations=$(curl -sS "$BASE_URL/locations" | jq -r '
        .Location[] |
        select(.Type == "Dining Courts") |
        .Name
    ')

    echo "$locations"
}

# Main program.
main() {
    check_dependencies

    if [ "$#" -ne 1 ]; then
        show_usage
        exit 1
    fi

    local date="$1"

    echo "================================"
    echo "       DINING COURT PICKER"
    echo "================================"
    echo

    local locations
    locations=$(get_locations)

    if [ -z "$locations" ]; then
        echo "Error: Could not retrieve dining court locations."
        exit 1
    fi

    local score_file="data/cache/scores_${date}.txt"
    mkdir -p data/cache
    > "$score_file"

    for location in $locations; do
        get_menu "$location" "$date"
    done

    echo
    echo "================================"
    echo "       DINING COURT RANKINGS"
    echo "================================"

    if [ -s "$score_file" ]; then
        sort -t '|' -k2,2nr "$score_file" |
        while IFS='|' read -r location score; do
            echo "$location: $score"
        done
    else
        echo "No dining courts could be ranked."
    fi
}

main "$@"