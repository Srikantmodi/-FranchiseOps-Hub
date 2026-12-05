/**
 * reduceErrors: turns whatever an Apex call, a wire or a platform call returns into a list of readable messages.
 * Written for this project (it is not a platform module).
 */
export function reduceErrors(errors) {
    if (!Array.isArray(errors)) {
        errors = [errors];
    }
    return errors
        .filter((error) => !!error)
        .map((error) => {
            if (Array.isArray(error.body)) {
                return error.body.map((item) => item.message);
            }
            if (error.body && typeof error.body.message === 'string') {
                return error.body.message;
            }
            if (error.body && Array.isArray(error.body.pageErrors) && error.body.pageErrors.length > 0) {
                return error.body.pageErrors.map((item) => item.message);
            }
            if (typeof error.message === 'string') {
                return error.message;
            }
            return error.statusText ? error.statusText : 'Unknown error';
        })
        .reduce((all, next) => all.concat(next), [])
        .filter((message) => !!message);
}