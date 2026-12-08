"""One public error contract; diagnostics stay in request-correlated server logs."""
import logging
from contextvars import ContextVar
from uuid import uuid4

from fastapi import HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.openapi.utils import get_openapi
from pydantic import BaseModel, Field
from starlette.exceptions import HTTPException as StarletteHTTPException
from starlette.responses import JSONResponse

logger = logging.getLogger('warehouse.errors')
current_request_id = ContextVar('warehouse_request_id', default='startup')


class AppError(HTTPException):
    def __init__(self, status: int, code: str, message: str, fields=None, headers=None):
        super().__init__(status, message, headers=headers)
        self.code = code
        self.fields = fields or {}


class ErrorBody(BaseModel):
    code: str
    message: str
    fields: dict[str, str] = Field(default_factory=dict)
    requestId: str


class ErrorEnvelope(BaseModel):
    error: ErrorBody


def request_id(request: Request) -> str:
    if not getattr(request.state, 'request_id', None):
        request.state.request_id = uuid4().hex
    current_request_id.set(request.state.request_id)
    return request.state.request_id


def error_response(request: Request, exc: Exception):
    fields, headers = {}, None
    if isinstance(exc, RequestValidationError):
        status, code, message = 422, 'VALIDATION_ERROR', 'Check the highlighted fields and try again.'
        for error in exc.errors():
            location = error.get('loc', ())
            name = '.'.join(str(part) for part in location[1:])
            kind = error.get('type', '')
            # Never echo submitted values, Pydantic input, or exception context.
            if kind == 'json_invalid':
                code, message = 'INVALID_JSON', 'Send a valid JSON request body.'
                continue
            text = 'This field is required.' if kind == 'missing' else 'Enter a valid value.'
            if kind == 'string_too_long':
                text = f"Use at most {error['ctx']['max_length']} characters."
            elif kind == 'string_too_short':
                text = f"Use at least {error['ctx']['min_length']} characters."
            elif kind == 'literal_error':
                text = 'Choose one of the supported values.'
            if name:
                fields.setdefault(name, text)
    elif isinstance(exc, StarletteHTTPException):
        status, headers = exc.status_code, exc.headers
        fallback = {400: 'BAD_REQUEST', 401: 'AUTH_REQUIRED', 403: 'FORBIDDEN', 404: 'NOT_FOUND', 405: 'METHOD_NOT_ALLOWED', 413: 'REQUEST_TOO_LARGE', 409: 'CONFLICT', 429: 'RATE_LIMITED'}
        code = getattr(exc, 'code', fallback.get(status, 'INTERNAL_ERROR' if status >= 500 else 'HTTP_ERROR'))
        message = str(exc.detail) if status < 500 or isinstance(exc, AppError) else 'Something went wrong on the server. Please try again.'
        fields = getattr(exc, 'fields', {})
    else:
        status, code, message = 500, 'INTERNAL_ERROR', 'Something went wrong on the server. Please try again.'
    identifier = request_id(request)
    if status >= 500:
        logger.error('request_id=%s method=%s path=%r status=%s code=%s', identifier, request.method, request.url.path, status, code,
                     exc_info=(type(exc), exc, exc.__traceback__))
    else:
        logger.warning('request_id=%s method=%s path=%r status=%s code=%s', identifier, request.method, request.url.path, status, code)
    return JSONResponse({'error': {'code': code, 'message': message, 'fields': fields, 'requestId': identifier}},
                        status_code=status, headers={**(headers or {}), 'X-Request-ID': identifier, 'Cache-Control': 'no-store'})


def install_error_handlers(app):
    async def handler(request, exc):
        return error_response(request, exc)

    app.add_exception_handler(StarletteHTTPException, handler)
    app.add_exception_handler(RequestValidationError, handler)
    app.add_exception_handler(Exception, handler)

    def openapi():
        if app.openapi_schema is None:
            schema = get_openapi(title=app.title, version=app.version, description=app.description, routes=app.routes)
            envelope = ErrorEnvelope.model_json_schema(ref_template='#/components/schemas/{model}')
            definitions = envelope.pop('$defs', {})
            schema.setdefault('components', {}).setdefault('schemas', {}).update({**definitions, 'ErrorEnvelope': envelope})
            for path in schema['paths'].values():
                for operation in path.values():
                    if not isinstance(operation, dict) or 'responses' not in operation:
                        continue
                    responses = operation['responses']
                    for status in set(responses) | {'400', '401', '403', '404', '422', '429', '500'}:
                        if status.isdigit() and int(status) >= 400:
                            responses[status] = {'description': responses.get(status, {}).get('description', 'Structured error'),
                                                 'headers': {'X-Request-ID': {'schema': {'type': 'string'}, 'description': 'Server-generated diagnostic reference'}},
                                                 'content': {'application/json': {'schema': {'$ref': '#/components/schemas/ErrorEnvelope'}}}}
            app.openapi_schema = schema
        return app.openapi_schema

    app.openapi = openapi
