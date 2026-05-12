curl -X POST \
  http://localhost:8181/v1/data/authz/allow \
  -H "Content-Type: application/json" \
  -d @tests/allow.json