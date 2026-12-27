import http from 'k6/http';
import { check } from 'k6';

export const options = { vus: 20, duration: '1m' };

export default function () {
  const res = http.post('http://order-service:8082/api/v1/orders',
    JSON.stringify({ productId: Number(__ENV.PRODUCT_ID), quantity: 1 }),
    { headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${__ENV.TOKEN}` } });
  check(res, { 'order created': (r) => r.status === 201 });
}
