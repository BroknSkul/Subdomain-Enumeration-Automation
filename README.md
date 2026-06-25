Subdomain-Enumeration-Automation

A bash script that automates subdomain discovery and recon for a target domain

## Usage
chmod +x subdomain_automation.sh
./subdomain_automation.sh example.com

## Output
- domain.txt — all found subdomains
- alive.txt  — live hosts
- takeover.txt — possible takeover targets

## Requirements
sublist3r, assetfinder, amass, httpx-toolkit, dig, curl

you can use your own wordlist or not it will work eitherway 
