# Sample Makefile — basic but missing important targets:
# Missing: lint, security-scan, docker-scan, test-coverage, staging-deploy

.PHONY: build test deploy clean

build:
	npm run build

test:
	npm test

deploy:
	ssh deploy@192.168.1.100 "cd /app && git pull && npm install && pm2 restart all"

clean:
	rm -rf dist/ node_modules/

docker-build:
	docker build -t myapp:latest .

docker-run:
	docker run -p 3000:3000 myapp:latest
