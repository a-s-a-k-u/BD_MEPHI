from check_audit import check_audit
import random
from examples import generate_examples

from create_tables import create_tables
from generate_E2 import generate_organization
from generate_E1 import generate_user
from generate_E3 import generate_department
from generate_E4 import generate_service
from generate_E5 import generate_regulation
from generate_E6 import generate_regulation_requirement
from generate_E7 import generate_application
from generate_E8 import generate_application_document
from generate_E9 import generate_document_version
from generate_E10 import generate_status_event
from generate_E11 import generate_interdept_request
from generate_E12 import generate_interdept_response
from generate_E13 import generate_accrual
from generate_E14 import generate_payment
from generate_E13_ import generate_accrual_payment
from generate_E15 import generate_appointment
from generate_E16 import generate_complaint
from generate_E17 import generate_complaint_decision


def run_all():
    random.seed(88)

    create_tables()

    generate_organization()
    generate_user()
    generate_department()
    generate_service()
    generate_regulation()
    generate_regulation_requirement()

    generate_application()
    generate_application_document()
    generate_document_version()

    generate_status_event()
    generate_interdept_request()
    generate_interdept_response()
    generate_accrual()
    generate_payment()
    generate_accrual_payment()

    generate_appointment()
    generate_complaint()
    generate_complaint_decision()
    generate_examples()
    check_audit()

if __name__ == "__main__":
    run_all()
