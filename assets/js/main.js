'use strict';

/* Шестерёнка — сценарии лендинга.
   1. Признак работающего JS для reveal-анимаций.
   2. Липкая шапка и прогресс чтения.
   3. Мобильное меню.
   4. Появление блоков при скролле.
   5. Маска телефона.
   6. Счётчик символов в описании проблемы.
   7. Валидация и отправка заявки в n8n (с ловушкой для ботов). */

document.documentElement.classList.add('js');

(function () {
  const header = document.getElementById('site-header');
  const burger = document.getElementById('burger');
  const nav = document.getElementById('site-nav');
  const progressBar = document.getElementById('progress-bar');

  /* --- Шапка и прогресс --- */

  function updateScrollUi() {
    const root = document.documentElement;
    const max = root.scrollHeight - root.clientHeight;
    const y = root.scrollTop;

    if (progressBar) {
      progressBar.style.transform = 'scaleX(' + (max > 0 ? Math.min(y / max, 1) : 0) + ')';
    }
    if (header) {
      header.classList.toggle('is-scrolled', y > 8);
    }
  }

  if (progressBar || header) {
    let ticking = false;
    window.addEventListener('scroll', function () {
      if (ticking) {
        return;
      }
      ticking = true;
      window.requestAnimationFrame(function () {
        updateScrollUi();
        ticking = false;
      });
    }, { passive: true });
    updateScrollUi();
  }

  /* --- Мобильное меню --- */

  function setMenu(open) {
    if (!burger || !nav) {
      return;
    }
    nav.classList.toggle('is-open', open);
    document.body.classList.toggle('nav-open', open);
    burger.setAttribute('aria-expanded', String(open));
    burger.setAttribute('aria-label', open ? 'Закрыть меню' : 'Открыть меню');
  }

  if (burger && nav) {
    burger.addEventListener('click', function () {
      setMenu(burger.getAttribute('aria-expanded') !== 'true');
    });

    nav.addEventListener('click', function (event) {
      if (event.target.closest('a')) {
        setMenu(false);
      }
    });

    document.addEventListener('keydown', function (event) {
      if (event.key === 'Escape' && nav.classList.contains('is-open')) {
        setMenu(false);
        burger.focus();
      }
    });

    window.addEventListener('resize', function () {
      if (window.innerWidth > 1024 && nav.classList.contains('is-open')) {
        setMenu(false);
      }
    });
  }

  /* --- Reveal при скролле --- */

  const revealItems = Array.prototype.slice.call(document.querySelectorAll('[data-reveal]'));
  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  if (revealItems.length) {
    if (!('IntersectionObserver' in window) || reduceMotion) {
      revealItems.forEach(function (item) {
        item.classList.add('is-visible');
      });
    } else {
      const observer = new IntersectionObserver(function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-visible');
            observer.unobserve(entry.target);
          }
        });
      }, { threshold: 0.15, rootMargin: '0px 0px -6% 0px' });

      revealItems.forEach(function (item) {
        observer.observe(item);
      });
    }
  }

  /* --- Маска телефона --- */

  const phoneInput = document.getElementById('f-phone');

  function formatPhone(raw) {
    let digits = raw.replace(/\D/g, '');

    if (digits.indexOf('8') === 0) {
      digits = '7' + digits.slice(1);
    }
    if (digits.indexOf('7') !== 0) {
      digits = '7' + digits;
    }
    digits = digits.slice(0, 11);

    let out = '+7';
    if (digits.length > 1) {
      out += ' (' + digits.slice(1, 4);
    }
    if (digits.length > 4) {
      out += ') ' + digits.slice(4, 7);
    }
    if (digits.length > 7) {
      out += '-' + digits.slice(7, 9);
    }
    if (digits.length > 9) {
      out += '-' + digits.slice(9, 11);
    }
    return out;
  }

  function phoneDigits(value) {
    return value.replace(/\D/g, '');
  }

  if (phoneInput) {
    phoneInput.addEventListener('input', function () {
      const formatted = formatPhone(phoneInput.value);
      if (phoneInput.value !== formatted) {
        phoneInput.value = formatted;
      }
      if (phoneInput.getAttribute('aria-invalid') === 'true' && phoneDigits(phoneInput.value).length === 11) {
        setFieldError(phoneInput, document.getElementById('f-phone-error'), '');
      }
    });
  }

  /* --- Валидация формы --- */

  const form = document.getElementById('callback-form');
  const successPanel = document.getElementById('form-success');
  const resetButton = document.getElementById('reset-form');
  const submitButton = document.getElementById('submit-btn');
  const submitLabel = document.getElementById('submit-label');
  const nameInput = document.getElementById('f-name');
  const carInput = document.getElementById('f-car');
  const commentInput = document.getElementById('f-comment');
  const consentInput = document.getElementById('f-consent');
  const serviceInput = document.getElementById('f-service');
  const formError = document.getElementById('form-error');
  const commentCounter = document.getElementById('f-comment-counter');

  /* Ловушка для ботов: поле вынесено за экран, человек его не видит
     и не заполняет. Заполненное поле — признак автозаполнения скриптом. */
  const trapInput = document.getElementById('f-company');

  function setFieldError(field, errorEl, message) {
    if (!field || !errorEl) {
      return;
    }
    if (message) {
      errorEl.textContent = message;
      errorEl.hidden = false;
      field.setAttribute('aria-invalid', 'true');
    } else {
      errorEl.textContent = '';
      errorEl.hidden = true;
      field.removeAttribute('aria-invalid');
    }
  }

  const checks = [
    {
      field: nameInput,
      error: document.getElementById('f-name-error'),
      valid: function () {
        return nameInput.value.trim().length >= 2;
      },
      message: 'Напишите имя — как к вам обращаться'
    },
    {
      field: phoneInput,
      error: document.getElementById('f-phone-error'),
      valid: function () {
        return phoneDigits(phoneInput.value).length === 11;
      },
      message: 'Нужен номер из 11 цифр — начните с +7'
    },
    {
      field: consentInput,
      error: document.getElementById('f-consent-error'),
      valid: function () {
        return consentInput.checked;
      },
      message: 'Без согласия на обработку данных мы не можем перезвонить'
    }
  ].filter(function (check) {
    return check.field && check.error;
  });

  if (nameInput) {
    nameInput.addEventListener('input', function () {
      if (nameInput.getAttribute('aria-invalid') === 'true' && nameInput.value.trim().length >= 2) {
        setFieldError(nameInput, checks[0].error, '');
      }
    });
  }

  if (consentInput) {
    consentInput.addEventListener('change', function () {
      if (consentInput.checked) {
        setFieldError(consentInput, document.getElementById('f-consent-error'), '');
      }
    });
  }

  /* --- Счётчик символов в описании проблемы --- */

  const COMMENT_LIMIT = commentInput ? Number(commentInput.getAttribute('maxlength')) || 600 : 600;

  function updateCommentCounter() {
    if (!commentInput || !commentCounter) {
      return;
    }
    const used = commentInput.value.length;
    commentCounter.textContent = used + ' / ' + COMMENT_LIMIT;
    commentCounter.classList.toggle('is-over', used >= COMMENT_LIMIT);
  }

  if (commentInput) {
    commentInput.addEventListener('input', updateCommentCounter);
    updateCommentCounter();
  }

  function validateAll() {
    let firstInvalid = null;

    checks.forEach(function (check) {
      const ok = check.valid();
      setFieldError(check.field, check.error, ok ? '' : check.message);
      if (!ok && !firstInvalid) {
        firstInvalid = check.field;
      }
    });

    if (firstInvalid) {
      firstInvalid.focus();
    }
    return !firstInvalid;
  }

  /* Адрес вебхука n8n (production URL). Хост должен быть разрешён
     в connect-src в CSP (index.html) — иначе браузер заблокирует запрос. */
  const WEBHOOK_URL = 'https://al0508.app.n8n.cloud/webhook/shesternya-lead';

  function inputValue(input) {
    return input ? input.value.trim() : '';
  }

  function showSuccess() {
    if (form && successPanel) {
      form.hidden = true;
      successPanel.hidden = false;
      const successButton = resetButton || successPanel.querySelector('button');
      if (successButton) {
        successButton.focus();
      }
    }
    submitButton.disabled = false;
    if (submitLabel) {
      submitLabel.textContent = 'Отправить заявку';
    }
  }

  function showSubmitError() {
    submitButton.disabled = false;
    if (submitLabel) {
      submitLabel.textContent = 'Отправить заявку';
    }
    if (formError) {
      formError.textContent = 'Не удалось отправить заявку. Проверьте связь и попробуйте ещё раз — или позвоните в сервис.';
      formError.hidden = false;
    }
  }

  /* Отправка заявки в n8n: вебхук принимает JSON и дописывает строку
     в Google Таблицу, в ответ приходит {"ok": true}.
     Поле «услуга» необязательное и уходит тем же запросом. */
  function submitForm() {
    /* Ловушку проверяем до валидации: бот заполняет все поля сразу,
       и подсказки об ошибках ему показывать незачем. */
    if (trapInput && trapInput.value.trim() !== '') {
      showSuccess();
      return;
    }

    if (!validateAll() || !submitButton) {
      return;
    }

    if (formError) {
      formError.textContent = '';
      formError.hidden = true;
    }
    submitButton.disabled = true;
    if (submitLabel) {
      submitLabel.textContent = 'Отправляем…';
    }

    if (!WEBHOOK_URL) {
      window.setTimeout(showSuccess, 650);
      return;
    }

    const payload = {
      name: inputValue(nameInput),
      phone: inputValue(phoneInput),
      car: inputValue(carInput),
      service: inputValue(serviceInput),
      comment: inputValue(commentInput),
      consent: consentInput ? consentInput.checked : false
    };

    window.fetch(WEBHOOK_URL, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    }).then(function (response) {
      return response.json().then(function (data) {
        if (!response.ok || !data || data.ok !== true) {
          throw new Error('Заявка не принята');
        }
        return data;
      }, function () {
        throw new Error('Ответ не JSON');
      });
    }).then(function () {
      showSuccess();
    }).catch(function () {
      showSubmitError();
    });
  }

  if (form) {
    form.addEventListener('submit', function (event) {
      event.preventDefault();
      submitForm();
    });
  }

  if (resetButton) {
    resetButton.addEventListener('click', function () {
      if (successPanel) {
        successPanel.hidden = true;
      }
      if (form) {
        form.hidden = false;
        form.reset();
      }
      checks.forEach(function (check) {
        setFieldError(check.field, check.error, '');
      });
      updateCommentCounter();
      if (nameInput) {
        nameInput.focus();
      }
    });
  }
})();
