#!/bin/bash

# Dining Court Picker
# Retrieves Purdue dining menus and ranks food options.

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
    echo "Usage: ./src/dining-picker.sh <meal> <goal>"
    echo
    echo "Meals: lunch, dinner"
    echo "Goals: bulk, cut, maintain"
}

# Main program
main() {
    check_dependencies

    echo "================================"
    echo "       DINING COURT PICKER"
    echo "================================"

    echo "Welcome to Dining Court Picker!"
}

main