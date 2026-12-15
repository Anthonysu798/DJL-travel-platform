// Session, account, traveler sign-up and the staff workspace are owned by security/**.
// This adapter keeps their position in the route order unchanged: they run before the product routes.
export function securityRoutes({ security, database, services, config }) {
  return function securityRoute({ request, method, path, query, body, now }) {
    return security.securityRoute({ request, method, path, query, body, database, services, config, now });
  };
}
