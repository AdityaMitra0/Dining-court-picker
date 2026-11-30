#!/bin/bash

# Dining Court Picker
# Retrieves Purdue dining menus and displays food options.

BASE_URL="https://api.hfs.purdue.edu/menus/v2"

# Check whether required tools are installed.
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

# Display instructions for running the program.
show_usage() {
    echo "Usage: ./src/dining-picker.sh <location> <date>"
    echo "Example: ./src/dining-picker.sh Wiley 2026-11-30"
}

# Retrieve and display a dining court menu.
get_menu() {
    local location="$1"
    local date="$2"

    echo "Fetching menu for $location on $date..."
    echo

    # Request the menu from Purdue's API.
    local response
    response=$(curl -sS "$BASE_URL/locations/$location/$date")

    # Check whether the API returned an error.
    if echo "$response" | jq -e '.ExceptionMessage' > /dev/null 2>&1; then
        echo "Error: Could not retrieve the menu."
        echo "$response" | jq -r '.Message'
        return 1
    fi

    # Display each station and its food items.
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
}

# Main program.
main() {
    check_dependencies

    if [ "$#" -ne 2 ]; then
        show_usage
        exit 1
    fi

    echo "================================"
    echo "       DINING COURT PICKER"
    echo "================================"
    echo

    get_menu "$1" "$2"
}

main "$@"