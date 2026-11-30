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
            | any($terms[]; ($name | ascii_downcase | contains(ascii_downcase)));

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

    echo "================================"
    echo "Dining Court: $location"
    echo "================================"

    local response
    response=$(get_cached_response \
    "$BASE_URL/locations/$location/$date" \
    "data/cache/menu_${location}_${date}.json")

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
    done

    echo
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

    for location in $locations; do
        get_menu "$location" "$date"
    done
}

main "$@"