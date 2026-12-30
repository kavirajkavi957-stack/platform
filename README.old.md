# Order Management Platform

A small e-commerce backend built as **Java microservices**. A customer places an order, the product and its stock are checked, the stock is reduced through **Kafka**, and a notification is recorded. The whole system starts with one `docker compose up`.

I built it to learn Spring Boot microservices end to end: service discovery, resilience, messaging, security, containers and monitoring.

## Architecture

```mermaid
flowchart LR
    client([Client]) -->|login| user[user-service :8084]
    client -->|POST /api/v1/orders| order[order-service :8082]
    client -->|products API| product[product-service :8081]

    order -->|looks up product-service| eureka{{eureka-server :8761}}
    product -.->|registers| eureka
    order -.->|registers| eureka
    notification -.->|registers| eureka

    order -->|HTTP via circuit breaker| product
    order -->|saves orders| ordersdb[(MySQL orders_db)]
    product -->|reads and writes| shopdb[(MySQL shop)]

    order -->|order-created event| kafka[[Kafka]]
    kafka -->|reduce stock| product
    kafka -->|create notification| notification[notification-service :8083]
    kafka -->|order-created| payment[payment-service :8085]
    payment -->|payment-completed or payment-failed| kafka
    kafka -->|payment result| order
    kafka -->|release stock after a failed payment| product

    prometheus[Prometheus :9090] -->|scrapes /actuator/prometheus| order
    prometheus --> product
    prometheus --> notification
    grafana[Grafana :3000] --> prometheus
```

## Services

| Service | Port | What it does |
|---|---|---|
| `eureka-server` | 8761 | Service registry. Services find each other by name |
| `product-service` | 8081 | Product catalog (CRUD) on MySQL with Spring JDBC. Consumes `order-created` events and reduces stock |
| `order-service` | 8082 | Creates orders. Calls product-service through a **circuit breaker**, stores orders in its own database, publishes `order-created` |
| `notification-service` | 8083 | Consumes `order-created` and records a notification |
| `user-service` | 8084 | Login endpoint that issues signed **JWT** tokens |
| `payment-service` | 8085 | Simulated payment (Strategy pattern, limit 100,000). Consumes `order-created`, publishes `payment-completed` or `payment-failed` |
| MySQL | 3306 | Two databases: `shop` (products) and `orders_db` (orders) |
| Kafka | 9092 | Topic `order-created` |
| Prometheus / Grafana | 9090 / 3000 | Metrics and dashboards |

## Tech stack

Java 21, Spring Boot 4, Spring JDBC (`JdbcTemplate`), Spring Cloud (Eureka, Resilience4j circuit breaker), Spring Kafka, Spring Security (Basic Auth, then JWT), MySQL 8.4, Docker and Docker Compose, Maven, JUnit 5, Mockito, H2 for repository tests, JaCoCo, Micrometer, Prometheus, Grafana, Swagger UI (springdoc).

## How an order flows

1. `POST /api/v1/orders` with a product id and a quantity.
2. `order-service` asks Eureka where `product-service` is and fetches the product. The call is wrapped in a **circuit breaker**: if product-service is down or slow, the client gets a clean `503` and nothing is saved.
3. It checks the stock (`409` if not enough, `404` if the product doesn't exist), calculates the total and saves the order in its own database.
4. It publishes `orderId,productId,quantity` to the Kafka topic `order-created`.
5. `product-service` consumes the event and reduces the stock. The SQL update refuses to go below zero.
6. `notification-service` consumes the same event and records a notification.

Each service owns its own data. No service reads another service's tables.

## Payment Saga

Orders are saved as `PENDING` and finish asynchronously. Each service owns one local step and reacts to events, with no central coordinator (a choreography-based Saga):

| Step | Service | Event in, event out |
|---|---|---|
| Reserve stock | `product-service` | `order-created` in |
| Pay | `payment-service` | `order-created` in, `payment-completed` or `payment-failed` out |
| Finish the order | `order-service` | `payment-completed` sets `PAID`, `payment-failed` sets `PAYMENT_FAILED` |
| Undo (compensation) | `product-service` | `payment-failed` in, stock is added back |
| Report | `notification-service` | `payment-completed` or `payment-failed` in |

The order status update only applies to `PENDING` orders, so a repeated event changes nothing. The payment rule is a `PaymentStrategy`: any amount up to 100,000 is approved, so one laptop (55,000) is paid and two laptops (110,000) fail, which is easy to demonstrate.
## Run it

**Prerequisites:** Docker Desktop, JDK 21, Maven. Before the first start, create your secrets file: `Copy-Item .env.example .env`, then replace the `change-me` values with your own random strings.

Clone the repositories **next to each other** (the compose file builds from `../<service>`):

```
dev/
  platform/  eureka-server/  product-service/  order-service/
  notification-service/  user-service/  payment-service/
```

Then:

```powershell
cd platform
powershell -ExecutionPolicy Bypass -File build-all.ps1   # builds the jars
docker compose up -d --build                             # starts everything
docker compose ps
```

Wait about 90 seconds, then open http://localhost:8761. The three registered services (`product-service`, `order-service`, `notification-service`) should be **UP**. `user-service` does not register with Eureka because clients call it directly.

`.env` (never committed) holds the secrets and tells Compose to read three files: `docker-compose.yml` (core), `docker-compose.monitoring.yml` (Prometheus and Grafana) and `docker-compose.security.yml` (user-service).

Stop everything with `docker compose down` (add `-v` to also wipe the databases).

## Try it

```powershell
# Seed data: product 1 is a Laptop with stock 10
Invoke-RestMethod http://localhost:8081/api/v1/products

# Place an order for 2 laptops
Invoke-RestMethod -Method Post -Uri http://localhost:8082/api/v1/orders -ContentType "application/json" -Body '{"productId":1,"quantity":2}'

# Stock is now 8, and a notification exists
Invoke-RestMethod http://localhost:8081/api/v1/products/1
Invoke-RestMethod http://localhost:8083/api/v1/notifications
```

Test the circuit breaker: `docker compose stop product-service`, then place an order. You get a `503` with a friendly message. Start it again with `docker compose start product-service` (give Eureka about a minute).

## API summary

| Method and path | Service | Access |
|---|---|---|
| `GET /api/v1/products`, `GET /api/v1/products/{id}` | product-service | open |
| `POST`, `PUT`, `DELETE /api/v1/products...` | product-service | **ADMIN** token |
| `POST /api/v1/orders`, `GET /api/v1/orders`, `GET /api/v1/orders/{id}` | order-service | open |
| `GET /api/v1/notifications` | notification-service | open |
| `POST /api/v1/auth/login` | user-service | open, returns a JWT |

Swagger UI: http://localhost:8081/swagger-ui.html

**Security demo:** log in as `admin` / `admin123` (role ADMIN) or `user` / `user123` (role USER) at `POST http://localhost:8084/api/v1/auth/login`, then send the token as `Authorization: Bearer <token>`. USER gets `403` on writes, no token gets `401`, ADMIN succeeds.

## Monitoring

- Prometheus: http://localhost:9090/targets
- Grafana: http://localhost:3000 (`admin` / `admin123`), data source already provisioned. Import dashboard **4701** (JVM Micrometer) and pick a service in the *Application* dropdown.

## Tests

Unit tests use JUnit 5 and Mockito. Repository tests run the real SQL against an in-memory H2 database. `mvn test` in a service folder runs them, and the JaCoCo report is written to `target/site/jacoco/index.html`.

## Design decisions

- **Database per service.** `product-service` and `order-service` never share tables.
- **Events for side effects.** Stock updates and notifications react to an event, so `order-service` doesn't call them and keeps working if they are down.
- **Circuit breaker only around the remote call.** Saving the order happens outside it, so a database problem isn't mislabelled as "product service unavailable".
- **Stateless security.** product-service validates the JWT signature itself and never calls user-service.
- **Config through environment variables.** Docker Compose overrides the datasource, Kafka and Eureka addresses without changing the code.

## Known limitations (what I would do next)

- The database password, JWT signing secret and Grafana password come from an untracked `.env` file, but a real deployment should use a secrets manager. The demo login users (`admin`, `user`) and the local-development defaults in each `application.properties` are still hard-coded.
- The JWT uses one shared secret. A production setup would use an identity provider such as Keycloak with public/private keys.
- Event messages are plain text (`orderId,productId,quantity`) and the stock consumer is not idempotent, so a redelivered event would reduce stock twice.
- The payment is simulated. Stock reduction and payment run in parallel, so a failed payment could in theory be compensated before the stock was reserved. A `stock-reserved` event would remove that race. The stock restore itself is not idempotent.
- Logs are not centralised (no Loki) and there is no distributed tracing.
- Demo passwords are for local use only.