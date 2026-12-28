# Order Management Platform

Event-driven microservices built with Java 21 and Spring Boot.

```mermaid
flowchart LR
    C[Client] --> O[order-service]
    O -- REST + circuit breaker --> P[product-service]
    O -- order-created --> K{{Kafka}}
    K --> P
    P -- stock-reserved --> K
    K --> Pay[payment-service]
    Pay -- payment-completed / payment-failed --> K
    K --> O
    K --> N[notification-service]
```

## Features
- Service discovery with Eureka (also includes user-service)
- JWT security on product and order APIs; orders visible to owner or admin
- Metrics (Prometheus), logs (Loki), traces (Tempo), viewed in Grafana
- JUnit and Mockito tests

## Run locally
1. Clone this repo and the service repos into the same folder.
2. In each service folder: `mvn clean package -DskipTests`
3. In `platform`, create `.env` with `MYSQL_ROOT_PASSWORD`, `JWT_SECRET` (32+ characters) and `GRAFANA_PASSWORD`.
4. Start everything:

```
docker compose -f docker-compose.yml -f docker-compose.monitoring.yml -f docker-compose.security.yml -f docker-compose.payment.yml up -d --build
```

Grafana: http://localhost:3000 | Eureka: http://localhost:8761

## One order, one trace
![Trace of an order](docs/trace.png)

## Test results
- Instruction coverage: product 97%, payment 94%, notification 93%, user 84%, order 80%
- k6, 20 virtual users, local Docker: about 115-125 requests/sec in repeat runs, no failed requests
- DB pool 10 vs 20: no consistent difference after reversing run order

## Known limitations
- The REST product lookup does not yet appear as a linked span in traces
- Local development setup only
- user-service uses hardcoded demo users; not for production

## Repositories
- [eureka-server](https://github.com/kavirajkavi957-stack/eureka-server)
- [user-service](https://github.com/kavirajkavi957-stack/user-service)
- [product-service](https://github.com/kavirajkavi957-stack/product-service)
- [order-service](https://github.com/kavirajkavi957-stack/order-service)
- [payment-service](https://github.com/kavirajkavi957-stack/payment-service)
- [notification-service](https://github.com/kavirajkavi957-stack/notification-service)

