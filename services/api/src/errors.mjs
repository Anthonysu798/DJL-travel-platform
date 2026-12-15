export class ServiceError extends Error {
  constructor(code, status = 400, message = code, details) {
    super(message);
    this.code = code;
    this.status = status;
    this.details = details;
  }
}

export function unavailable() {
  return new ServiceError('NOT_FOUND', 404, 'This record is unavailable.');
}
